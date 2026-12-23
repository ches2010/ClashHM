// 鸿蒙（OpenHarmony）出站适配。
//
// 背景（v0.4.5 真机日志的根因）：
//   1) 鸿蒙不允许应用使用 netlink；mihomo 的 loopback 检测在 DIRECT 的 UDP
//      拨号里会调 iface.IsLocalIp → net.Interfaces() → 报
//      "route ip+net: netlinkrib: permission denied"，导致 DIRECT UDP / DNS 上游全失败。
//      与 ClashMetaForAndroid 一样关闭该检测。
//   2) Go 绕过 libc 的进程保护，出站 socket 会再次进入 TUN；用 Network Kit 的
//      OH_NetConn_BindSocket 把每个出站 socket 绑定到默认物理网络（ArkClash 同款做法）。
//
// v0.4.11（D-15）：个别网络状态下 OH_NetConn_BindSocket 会持续返回 401（参数/句柄
// 失效），导致全部出站拨号失败。这里改为：每 socket 最多试 3 次（30/60ms 间隔），
// 失败时把 code / stage / netId 追加到 config/netdiag.log（限频）便于定位。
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

// 返回 0 成功；非 0 为错误码。*out_stage：1=取默认网络失败或 netId 无效，2=BindSocket 失败
static int32_t clashhm_bind_default_net(int32_t fd, int32_t *out_netid, int32_t *out_stage) {
	NetConn_NetHandle handle = {0};
	int32_t ret = OH_NetConn_GetDefaultNet(&handle);
	if (out_netid != 0) { *out_netid = handle.netId; }
	if (ret != 0 || handle.netId <= 0) {
		if (out_stage != 0) { *out_stage = 1; }
		return ret != 0 ? ret : -1;
	}
	ret = OH_NetConn_BindSocket(fd, &handle);
	if (out_stage != 0) { *out_stage = 2; }
	return ret;
}
*/
import "C"

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"syscall"
	"time"
	_ "unsafe"

	"github.com/metacubex/mihomo/component/dialer"
)

//go:linkname disableLoopBackDetector github.com/metacubex/mihomo/component/loopback.disableLoopBackDetector
var disableLoopBackDetector bool

// 并发保护：测速/首屏可能瞬时拉起多条拨号
var socketHookSlots = make(chan struct{}, 8)

var (
	netDiagMu   sync.Mutex
	netDiagLast time.Time
)

func init() {
	disableLoopBackDetector = true
	dialer.DefaultSocketHook = clashhmSocketHook
}

func clashhmSocketHook(_, _ string, conn syscall.RawConn) error {
	socketHookSlots <- struct{}{}
	defer func() { <-socketHookSlots }()

	code := 0
	netid := 0
	stage := 0
	for attempt := 0; attempt < 3; attempt++ {
		if err := conn.Control(func(fd uintptr) {
			var c C.int32_t
			var n C.int32_t
			var s C.int32_t
			c = C.clashhm_bind_default_net(C.int32_t(fd), &n, &s)
			code = int(c)
			netid = int(n)
			stage = int(s)
		}); err != nil {
			code = -2
			stage = 0
			break
		}
		if code == 0 {
			return nil
		}
		time.Sleep(time.Duration(30*(attempt+1)) * time.Millisecond)
	}
	noteBindFailure(code, netid, stage)
	return fmt.Errorf("bind socket to default net failed: code=%d stage=%d netId=%d", code, stage, netid)
}

// noteBindFailure 把绑定失败写入 config/netdiag.log（5s 限频、>32KB 轮转）
func noteBindFailure(code, netid, stage int) {
	netDiagMu.Lock()
	defer netDiagMu.Unlock()
	if time.Since(netDiagLast) < 5*time.Second {
		return
	}
	netDiagLast = time.Now()
	dir := diagHomeDir()
	if dir == "" {
		return
	}
	path := filepath.Join(dir, "netdiag.log")
	if st, err := os.Stat(path); err == nil && st.Size() > 32*1024 {
		_ = os.Remove(path)
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600)
	if err != nil {
		return
	}
	defer f.Close()
	line := time.Now().UTC().Format(time.RFC3339) + " bind-default-net failed code=" +
		strconv.Itoa(code) + " stage=" + strconv.Itoa(stage) + " netId=" + strconv.Itoa(netid) + "\n"
	_, _ = f.WriteString(line)
}
