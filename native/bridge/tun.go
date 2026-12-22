package main

import (
	"io"
	"net/netip"
	"strings"

	mconst "github.com/metacubex/mihomo/constant"
	lc "github.com/metacubex/mihomo/listener/config"
	"github.com/metacubex/mihomo/listener/sing_tun"
	"github.com/metacubex/mihomo/tunnel"
)

// startTun 用 VPN 扩展传下来的 TUN fd 启动 sing_tun 监听。
// 路由、VPN 授权由 ArkTS / VPN 扩展负责，因此 AutoRoute、AutoDetectInterface 均为 false。
// 参考：ClashMetaForAndroid 的 native/tun/tun.go（GPL-3.0）。
func startTun(s *session, fd int) (io.Closer, error) {
	stack, ok := mconst.StackTypeMapping[s.Stack]
	if !ok {
		stack = mconst.TunSystem
	}

	options := lc.Tun{
		Enable:              true,
		Device:              sing_tun.InterfaceName,
		Stack:               stack,
		DNSHijack:           []string{s.DNSHijack},
		AutoRoute:           false,
		AutoDetectInterface: false,
		Inet4Address:        parsePrefixes(s.Inet4Address),
		Inet6Address:        parsePrefixes(s.Inet6Address),
		MTU:                 uint32(s.MTU),
		FileDescriptor:      fd,
	}
	return sing_tun.New(options, tunnel.Tunnel)
}

func parsePrefixes(raw string) []netip.Prefix {
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	var out []netip.Prefix
	for _, item := range strings.Split(raw, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		if p, err := netip.ParsePrefix(item); err == nil {
			out = append(out, p)
		}
	}
	return out
}
