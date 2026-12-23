// 鸿蒙（OpenHarmony）出站适配。
//
// 背景（v0.4.5 真机日志的根因）：
//   1) 鸿蒙不允许应用使用 netlink；mihomo 的 loopback 检测在 DIRECT 的 UDP
//      拨号里会调 iface.IsLocalIp → net.Interfaces() → 报
//      "route ip+net: netlinkrib: permission denied"，导致 DIRECT UDP / DNS 上游全失败。
//      与 ClashMetaForAndroid 一样关闭该检测。
//   2) Go 绕过 libc 的进程保护，出站 socket 会再次进入 TUN；用 Network Kit 的
//      OH_NetConn_BindSocket 把每个出站 socket 绑定到默认物理网络（ArkClash 同款做法）。
package main

/*
#cgo LDFLAGS: -lnet_connection
#include <stdint.h>

#if __has_include(<network/netmanager/net_connection.h>)
#include <network/netmanager/net_connection.h>
#else
typedef struct NetConn_NetHandle {
	int32_t netId;
} NetConn_NetHandle;

extern int32_t OH_NetConn_GetDefaultNet(NetConn_NetHandle *netHandle);
extern int32_t OH_NetConn_BindSocket(int32_t socketFd, NetConn_NetHandle *netHandle);
#endif

static int32_t clashhm_bind_default_net(int32_t fd) {
	NetConn_NetHandle handle = {0};
	int32_t ret = OH_NetConn_GetDefaultNet(&handle);
	if (ret != 0) {
		return ret;
	}
	return OH_NetConn_BindSocket(fd, &handle);
}
*/
import "C"

import (
	"fmt"
	"syscall"
	_ "unsafe"

	"github.com/metacubex/mihomo/component/dialer"
)

//go:linkname disableLoopBackDetector github.com/metacubex/mihomo/component/loopback.disableLoopBackDetector
var disableLoopBackDetector bool

// 并发保护：测速/首屏可能瞬时拉起多条拨号
var socketHookSlots = make(chan struct{}, 8)

func init() {
	disableLoopBackDetector = true
	dialer.DefaultSocketHook = clashhmSocketHook
}

func clashhmSocketHook(_, _ string, conn syscall.RawConn) error {
	socketHookSlots <- struct{}{}
	defer func() { <-socketHookSlots }()
	var result C.int32_t
	if err := conn.Control(func(fd uintptr) {
		result = C.clashhm_bind_default_net(C.int32_t(fd))
	}); err != nil {
		return err
	}
	if result != 0 {
		return fmt.Errorf("bind socket to default net failed: %d", int(result))
	}
	return nil
}
