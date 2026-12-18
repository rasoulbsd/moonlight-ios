// Package main puts Sunward on a Tailscale network by itself, without the
// Tailscale app or a VPN. It's built into a static library for iOS.
//
// The streaming code only knows ordinary sockets, so connections to a PC on the
// tailnet go through forwards: Sunward connects to a port on 127.0.0.1, and the
// traffic continues to the PC inside the tailnet connection.
package main

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"reflect"
	"sort"
	"strconv"
	"sync"
	"time"
	"unsafe"

	"gvisor.dev/gvisor/pkg/tcpip"
	"gvisor.dev/gvisor/pkg/tcpip/adapters/gonet"
	"tailscale.com/client/local"
	"tailscale.com/ipn/ipnstate"
	"tailscale.com/tsnet"
	"tailscale.com/types/logger"
)

type node struct {
	srv *tsnet.Server
	lc  *local.Client

	mu       sync.Mutex
	forwards map[string]*forward
}

type peer struct {
	Name    string `json:"name"`
	DNSName string `json:"dnsName"`
	IP      string `json:"ip"`
	OS      string `json:"os"`
	Online  bool   `json:"online"`
}

type status struct {
	// NoState, NeedsLogin, NeedsMachineAuth, Starting, Running or Stopped
	State   string `json:"state"`
	AuthURL string `json:"authURL"`
	IP      string `json:"ip"`
	Tailnet string `json:"tailnet"`
	Peers   []peer `json:"peers"`
	Error   string `json:"error"`
}

func startNode(dir, hostname, controlURL string, logf logger.Logf) (*node, error) {
	srv := &tsnet.Server{Dir: dir, Hostname: hostname, ControlURL: controlURL, Logf: logf, UserLogf: logf}
	if err := srv.Start(); err != nil {
		return nil, err
	}
	lc, err := srv.LocalClient()
	if err != nil {
		srv.Close()
		return nil, err
	}
	return &node{srv: srv, lc: lc, forwards: map[string]*forward{}}, nil
}

func (n *node) close() {
	n.closeForwards()
	n.srv.Close()
}

func (n *node) status(ctx context.Context) status {
	st, err := n.lc.Status(ctx)
	if err != nil {
		return status{State: "NoState", Error: err.Error()}
	}
	out := status{State: st.BackendState, AuthURL: st.AuthURL, Peers: []peer{}}
	if ip := firstIPv4(st.TailscaleIPs); ip.IsValid() {
		out.IP = ip.String()
	}
	if st.CurrentTailnet != nil {
		out.Tailnet = st.CurrentTailnet.Name
	}
	for _, p := range st.Peer {
		if ip := firstIPv4(p.TailscaleIPs); ip.IsValid() {
			out.Peers = append(out.Peers, peer{Name: peerName(p), DNSName: p.DNSName, IP: ip.String(), OS: p.OS, Online: p.Online})
		}
	}
	sort.Slice(out.Peers, func(i, j int) bool { return out.Peers[i].Name < out.Peers[j].Name })
	return out
}

func peerName(p *ipnstate.PeerStatus) string {
	if p.HostName != "" {
		return p.HostName
	}
	return p.DNSName
}

func firstIPv4(ips []netip.Addr) netip.Addr {
	for _, ip := range ips {
		if ip.Is4() {
			return ip
		}
	}
	return netip.Addr{}
}

// reachable reports whether a TCP port answers on a tailnet address.
func (n *node) reachable(host string, port int, timeout time.Duration) bool {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	c, err := n.srv.Dial(ctx, "tcp", net.JoinHostPort(host, strconv.Itoa(port)))
	if err != nil {
		return false
	}
	c.Close()
	return true
}

// A forward listens on 127.0.0.1 and carries everything to one port of a PC.
type forward struct {
	network, remote string
	localPort       int
	close           func()
}

// forward opens a forward, or returns the one that's already open. With localPort
// 0 any free port is used. Otherwise it's that port exactly, and an older forward
// on it to another PC is closed: a stream uses fixed ports, one stream at a time.
func (n *node) forward(network, host string, port, localPort int) (int, error) {
	if network != "tcp" && network != "udp" {
		return 0, fmt.Errorf("unknown network %q", network)
	}
	remote := net.JoinHostPort(host, strconv.Itoa(port))
	key := fmt.Sprintf("%s %s %d", network, remote, localPort)

	n.mu.Lock()
	defer n.mu.Unlock()
	if f := n.forwards[key]; f != nil {
		return f.localPort, nil
	}
	if localPort != 0 {
		for k, f := range n.forwards {
			if f.network == network && f.localPort == localPort {
				f.close()
				delete(n.forwards, k)
			}
		}
	}
	f := &forward{network: network, remote: remote}
	var err error
	if network == "tcp" {
		err = n.listenTCP(f, localPort)
	} else {
		err = n.listenUDP(f, localPort)
	}
	if err != nil {
		return 0, err
	}
	n.forwards[key] = f
	return f.localPort, nil
}

func (n *node) closeForwards() {
	n.mu.Lock()
	defer n.mu.Unlock()
	for k, f := range n.forwards {
		f.close()
		delete(n.forwards, k)
	}
}

func (n *node) dial(network, remote string) (net.Conn, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	return n.srv.Dial(ctx, network, remote)
}

func (n *node) listenTCP(f *forward, port int) error {
	l, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1), Port: port})
	if err != nil {
		return err
	}
	f.localPort = l.Addr().(*net.TCPAddr).Port
	f.close = func() { l.Close() }
	go func() {
		for {
			c, err := l.AcceptTCP()
			if err != nil {
				return
			}
			go func() {
				defer c.Close()
				up, err := n.dial("tcp", f.remote)
				if err != nil {
					// Looks like a refused connection to the streaming code
					c.SetLinger(0)
					return
				}
				defer up.Close()
				pipe(c, up)
			}()
		}
	}()
	return nil
}

type closeWriter interface{ CloseWrite() error }

// pipe copies both ways until both sides are done. A finished side is only half
// closed: RTSP and HTTP replies can arrive after the request's end.
func pipe(a, b net.Conn) {
	var wg sync.WaitGroup
	copyTo := func(dst, src net.Conn) {
		defer wg.Done()
		buf := make([]byte, 32<<10)
		for {
			k, err := src.Read(buf)
			if k > 0 {
				if _, werr := dst.Write(buf[:k]); werr != nil {
					src.Close()
					return
				}
			}
			if err != nil {
				if cw, ok := dst.(closeWriter); ok {
					cw.CloseWrite()
				} else {
					dst.Close()
				}
				return
			}
		}
	}
	wg.Add(2)
	go copyTo(a, b)
	go copyTo(b, a)
	wg.Wait()
}

const (
	udpBuffer = 4 << 20
	udpIdle   = 2 * time.Minute
)

// growReceiveBuffer makes room for the bursts of video. The network stack inside
// Tailscale holds only 32 KB for a UDP connection, a fraction of one frame, and has
// no public way to change that. It reports whether it worked.
func growReceiveBuffer(c net.Conn, size int64) bool {
	u, ok := c.(*gonet.UDPConn)
	if !ok {
		return false
	}
	field := reflect.ValueOf(u).Elem().FieldByName("ep")
	if !field.IsValid() || field.Type() != reflect.TypeFor[tcpip.Endpoint]() {
		return false
	}
	ep := *(*tcpip.Endpoint)(unsafe.Pointer(field.UnsafeAddr()))
	ep.SocketOptions().SetReceiveBufferSize(size, true)
	return ep.SocketOptions().GetReceiveBufferSize() >= size
}

func (n *node) listenUDP(f *forward, port int) error {
	l, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: port})
	if err != nil {
		return err
	}
	// Video arrives in bursts of hundreds of packets per frame
	l.SetReadBuffer(udpBuffer)
	l.SetWriteBuffer(udpBuffer)
	f.localPort = l.LocalAddr().(*net.UDPAddr).Port

	var mu sync.Mutex
	flows := map[netip.AddrPort]net.Conn{}
	closed := false
	f.close = func() {
		mu.Lock()
		defer mu.Unlock()
		closed = true
		l.Close()
		for _, c := range flows {
			c.Close()
		}
	}

	// One tailnet connection for each local socket, so replies find their way back
	open := func(from netip.AddrPort) net.Conn {
		mu.Lock()
		defer mu.Unlock()
		if c := flows[from]; c != nil || closed {
			return c
		}
		c, err := n.dial("udp", f.remote)
		if err != nil {
			return nil
		}
		growReceiveBuffer(c, udpBuffer)
		flows[from] = c
		go func() {
			defer func() {
				mu.Lock()
				if flows[from] == c {
					delete(flows, from)
				}
				mu.Unlock()
				c.Close()
			}()
			buf := make([]byte, 64<<10)
			for {
				c.SetReadDeadline(time.Now().Add(udpIdle))
				k, err := c.Read(buf)
				if err != nil {
					return
				}
				if _, err := l.WriteToUDPAddrPort(buf[:k], from); errors.Is(err, net.ErrClosed) {
					return
				}
			}
		}()
		return c
	}
	go func() {
		buf := make([]byte, 64<<10)
		for {
			k, from, err := l.ReadFromUDPAddrPort(buf)
			if errors.Is(err, net.ErrClosed) {
				return
			}
			if err != nil {
				// The streaming code closed its socket while packets were still coming
				continue
			}
			if c := open(from); c != nil {
				c.Write(buf[:k])
			}
		}
	}()
	return nil
}
