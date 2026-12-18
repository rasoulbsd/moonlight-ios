package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"tailscale.com/tsnet"
	"tailscale.com/tstest/integration"
	"tailscale.com/tstest/integration/testcontrol"
	"tailscale.com/types/logger"
)

// A tailnet of two: our node, and a "PC".
func testTailnet(t *testing.T) (*node, *tsnet.Server, string) {
	t.Helper()
	derp := integration.RunDERPAndSTUN(t, logger.Discard, "127.0.0.1")
	control := &testcontrol.Server{DERPMap: derp, DNSConfig: nil, MagicDNSDomain: "tail-scale.ts.net", Logf: logger.Discard}
	control.HTTPTestServer = httptest.NewUnstartedServer(control)
	control.HTTPTestServer.Start()
	t.Cleanup(control.HTTPTestServer.Close)

	pc := &tsnet.Server{Dir: t.TempDir(), Hostname: "pc", ControlURL: control.HTTPTestServer.URL, Logf: logger.Discard, UserLogf: logger.Discard}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if _, err := pc.Up(ctx); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { pc.Close() })
	ip4, _ := pc.TailscaleIPs()

	n, err := startNode(t.TempDir(), "sunward-test", control.HTTPTestServer.URL, logger.Discard)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(n.close)
	for deadline := time.Now().Add(30 * time.Second); ; time.Sleep(100 * time.Millisecond) {
		st := n.status(context.Background())
		if st.State == "Running" && len(st.Peers) == 1 {
			if st.Peers[0].IP != ip4.String() || st.Peers[0].Name != "pc" {
				t.Fatalf("unexpected peer %+v", st.Peers[0])
			}
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("never connected: %+v", st)
		}
	}
	return n, pc, ip4.String()
}

func TestHTTP(t *testing.T) {
	n, pc, ip := testTailnet(t)
	l, err := pc.Listen("tcp", ":47989")
	if err != nil {
		t.Fatal(err)
	}
	body := bytes.Repeat([]byte("sunshine"), 1<<17)
	go http.Serve(l, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.Write(body) }))

	if !n.reachable(ip, 47989, 5*time.Second) {
		t.Error("the open port isn't reachable")
	}
	if n.reachable(ip, 47990, 2*time.Second) {
		t.Error("a closed port is reachable")
	}
	port, err := n.forward("tcp", ip, 47989, 0)
	if err != nil {
		t.Fatal(err)
	}
	if again, _ := n.forward("tcp", ip, 47989, 0); again != port {
		t.Errorf("the second forward got port %d, not %d", again, port)
	}
	for i := 0; i < 3; i++ {
		resp, err := http.Get(fmt.Sprintf("http://127.0.0.1:%d/serverinfo", port))
		if err != nil {
			t.Fatal(err)
		}
		got, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		if !bytes.Equal(got, body) {
			t.Fatalf("got %d bytes, want %d", len(got), len(body))
		}
	}
}

// Like a stream: the client pings the video port, then the PC sends 100 Mbps of
// 1 KB packets in bursts of a frame, 60 times a second, with larger full pictures.
func TestVideo(t *testing.T) {
	n, pc, ip := testTailnet(t)
	server, err := pc.ListenPacket("udp", net.JoinHostPort(ip, "47998"))
	if err != nil {
		t.Fatal(err)
	}
	defer server.Close()
	if _, err := n.forward("udp", ip, 47998, 47998); err != nil {
		t.Fatal(err)
	}
	client, err := net.DialUDP("udp4", nil, &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: 47998})
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()
	client.SetReadBuffer(4 << 20)

	const packetSize, frames = 1024 + 16, 300
	const perFrame = 100_000_000 / 8 / packetSize / 60
	const bigFrame, bigEvery = 4 * perFrame, 30 // a full picture now and then
	const count = frames*perFrame + frames/bigEvery*(bigFrame-perFrame)
	go func() {
		buf := make([]byte, 64)
		_, from, err := server.ReadFrom(buf)
		if err != nil {
			return
		}
		packet := make([]byte, packetSize)
		tick := time.NewTicker(time.Second / 60)
		defer tick.Stop()
		for f := 0; f < frames; f++ {
			<-tick.C
			size := perFrame
			if f%bigEvery == 0 {
				size = bigFrame
			}
			for p := 0; p < size; p++ {
				binary.BigEndian.PutUint64(packet, uint64(time.Now().UnixNano()))
				server.WriteTo(packet, from)
			}
		}
	}()

	// The first ping may open the path
	client.Write([]byte("PING"))
	received := 0
	var total, worst time.Duration
	buf := make([]byte, 4096)
	client.SetReadDeadline(time.Now().Add(15 * time.Second))
	for received < count {
		k, err := client.Read(buf)
		if err != nil {
			break
		}
		if k != packetSize {
			t.Fatalf("a packet of %d bytes arrived as %d", packetSize, k)
		}
		delay := time.Since(time.Unix(0, int64(binary.BigEndian.Uint64(buf))))
		total += delay
		worst = max(worst, delay)
		received++
		client.SetReadDeadline(time.Now().Add(2 * time.Second))
	}
	lost := 100 - 100*float64(received)/float64(count)
	t.Logf("%d packets, %.2f%% lost, average delay %v, worst %v", received, lost, total/time.Duration(max(received, 1)), worst)
	if lost > 1 {
		t.Errorf("%.2f%% of the video was lost", lost)
	}
}

// Closing and opening a fixed port again, as after the app was in the background
func TestReopen(t *testing.T) {
	n, _, ip := testTailnet(t)
	for i := 0; i < 5; i++ {
		if _, err := n.forward("udp", ip, 47999, 47999); err != nil {
			t.Fatal(err)
		}
		n.closeForwards()
	}
	if len(n.forwards) != 0 {
		t.Errorf("%d forwards left", len(n.forwards))
	}
}

// Tells when a new version of the library changed what growReceiveBuffer relies on
func TestGrowReceiveBuffer(t *testing.T) {
	n, _, ip := testTailnet(t)
	c, err := n.dial("udp", net.JoinHostPort(ip, "47998"))
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if !growReceiveBuffer(c, udpBuffer) {
		t.Errorf("couldn't grow the receive buffer of a %T", c)
	}
}
