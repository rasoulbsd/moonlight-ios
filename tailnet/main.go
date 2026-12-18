package main

// #include <stdlib.h>
import "C"

import (
	"context"
	"encoding/json"
	"log"
	"sync"
	"time"

	"tailscale.com/envknob"
	"tailscale.com/types/logger"
)

// The exported functions can be called from any thread. Returned strings belong to
// the caller, who frees them with free(). There's one node for the whole app.

var (
	currentMu sync.Mutex
	current   *node
)

func get() *node {
	currentMu.Lock()
	defer currentMu.Unlock()
	return current
}

// SunwardTailnetStart joins the tailnet, or continues with the sign-in kept in dir.
// It returns nil, or an error message. Connecting goes on in the background.
//
//export SunwardTailnetStart
func SunwardTailnetStart(dir, hostname *C.char) *C.char {
	currentMu.Lock()
	defer currentMu.Unlock()
	if current != nil {
		return nil
	}
	// Don't upload logs to Tailscale
	envknob.SetNoLogsNoSupport()
	n, err := startNode(C.GoString(dir), C.GoString(hostname), "", logger.RateLimitedFn(log.Printf, time.Second, 5, 100))
	if err != nil {
		return C.CString(err.Error())
	}
	current = n
	return nil
}

// SunwardTailnetStop leaves the tailnet, but stays signed in.
//
//export SunwardTailnetStop
func SunwardTailnetStop() {
	currentMu.Lock()
	n := current
	current = nil
	currentMu.Unlock()
	if n != nil {
		n.close()
	}
}

// SunwardTailnetSignOut removes this device from the tailnet and stops.
//
//export SunwardTailnetSignOut
func SunwardTailnetSignOut() {
	if n := get(); n != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		n.lc.Logout(ctx)
	}
	SunwardTailnetStop()
}

// SunwardTailnetStatus returns the status as JSON.
//
//export SunwardTailnetStatus
func SunwardTailnetStatus() *C.char {
	st := status{State: "Stopped", Peers: []peer{}}
	if n := get(); n != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		st = n.status(ctx)
	}
	out, _ := json.Marshal(st)
	return C.CString(string(out))
}

// SunwardTailnetReachable reports whether a TCP port of a PC answers.
//
//export SunwardTailnetReachable
func SunwardTailnetReachable(host *C.char, port, milliseconds C.int) C.int {
	n := get()
	if n != nil && n.reachable(C.GoString(host), int(port), time.Duration(milliseconds)*time.Millisecond) {
		return 1
	}
	return 0
}

// SunwardTailnetForward makes a port of a PC available on 127.0.0.1 and returns the
// local port, or -1. With localPort 0 it's any free port.
//
//export SunwardTailnetForward
func SunwardTailnetForward(network, host *C.char, port, localPort C.int) C.int {
	n := get()
	if n == nil {
		return -1
	}
	p, err := n.forward(C.GoString(network), C.GoString(host), int(port), int(localPort))
	if err != nil {
		log.Printf("forward: %v", err)
		return -1
	}
	return C.int(p)
}

// SunwardTailnetCloseForwards closes all forwards, for after iOS has suspended the
// app, which can leave listening sockets dead.
//
//export SunwardTailnetCloseForwards
func SunwardTailnetCloseForwards() {
	if n := get(); n != nil {
		n.closeForwards()
	}
}

func main() {}
