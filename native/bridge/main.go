// ClashHM 内核桥（c-shared）。
// 只由 VPN 扩展进程加载；UI 进程不加载本库（见 docs/architecture.md）。
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"encoding/json"
	"io"
	"strings"
	"sync"
	"unsafe"

	mlog "github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
)

// 返回码（ArkTS 侧再映射为 docs/technical-plan.md 5.5 的 E_* 错误码）
const (
	CodeOK             = 0
	CodeInvalidArg     = 1
	CodeSessionInvalid = 2
	CodeConfigFailed   = 3
	CodeTunFailed      = 4
	CodeNotRunning     = 5
	CodeReloadFailed   = 6
)

type runtimeState struct {
	session *session
	closer  io.Closer
}

type validateResult struct {
	OK      bool   `json:"ok"`
	Message string `json:"message,omitempty"`
}

var (
	stateMu   sync.Mutex
	active    *runtimeState
	lastError string
)

func setLastError(msg string) {
	lastError = msg
}

// ClashLastError 返回最近一次失败原因（成功启动后清空）。调用方用 ClashFreeString 释放。
//
//export ClashLastError
func ClashLastError() *C.char {
	return C.CString(lastError)
}

// ClashStartVpn 启动内核：应用配置 → 绑定 TUN fd。
//
//export ClashStartVpn
func ClashStartVpn(sessionJSON *C.char, fd C.int) C.int {
	if sessionJSON == nil || fd < 0 {
		return C.int(CodeInvalidArg)
	}

	sess, err := parseSession(C.GoString(sessionJSON))
	if err != nil {
		setLastError("invalid session: " + err.Error())
		mlog.Warnln("[clashhm] invalid session: %s", err.Error())
		return C.int(CodeSessionInvalid)
	}

	stateMu.Lock()
	defer stateMu.Unlock()

	if active != nil {
		stopLocked()
	}

	if err := applyConfigFile(sess); err != nil {
		setLastError("apply config: " + err.Error())
		mlog.Errorln("[clashhm] apply config failed: %s", err.Error())
		return C.int(CodeConfigFailed)
	}

	closer, err := startTun(sess, int(fd))
	if err != nil {
		setLastError("start tun: " + err.Error())
		mlog.Errorln("[clashhm] start tun failed: %s", err.Error())
		unloadConfig()
		return C.int(CodeTunFailed)
	}

	setLastError("")
	active = &runtimeState{session: sess, closer: closer}
	return C.int(CodeOK)
}

// ClashStopVpn 停止内核并关闭 TUN。
//
//export ClashStopVpn
func ClashStopVpn() C.int {
	stateMu.Lock()
	defer stateMu.Unlock()

	if active == nil {
		return C.int(CodeNotRunning)
	}
	stopLocked()
	return C.int(CodeOK)
}

func stopLocked() {
	if active != nil && active.closer != nil {
		_ = active.closer.Close()
	}
	active = nil
	unloadConfig()
}

// ClashReloadConfig 重新应用当前会话配置；失败时保留旧配置（调用方回滚）。
//
//export ClashReloadConfig
func ClashReloadConfig() C.int {
	stateMu.Lock()
	defer stateMu.Unlock()

	if active == nil || active.session == nil {
		return C.int(CodeNotRunning)
	}
	if err := applyConfigFile(active.session); err != nil {
		setLastError("reload config: " + err.Error())
		mlog.Errorln("[clashhm] reload config failed: %s", err.Error())
		return C.int(CodeReloadFailed)
	}
	return C.int(CodeOK)
}

// ClashValidateConfig 用内核解析器校验 YAML，返回 JSON：{"ok":bool,"message":string}。
// 返回字符串由 Go 堆分配，调用方必须用 ClashFreeString 释放。
//
//export ClashValidateConfig
func ClashValidateConfig(yamlPath *C.char) *C.char {
	if yamlPath == nil {
		return C.CString(`{"ok":false,"message":"empty path"}`)
	}
	ok, msg := validateConfigFile(C.GoString(yamlPath))
	res, err := json.Marshal(validateResult{OK: ok, Message: msg})
	if err != nil {
		return C.CString(`{"ok":false,"message":"marshal failed"}`)
	}
	return C.CString(string(res))
}

// ClashSetMode 切换出站模式：rule / global / direct（对应 mihomo tunnel.SetMode）。
//
//export ClashSetMode
func ClashSetMode(mode *C.char) C.int {
	if mode == nil {
		return C.int(CodeInvalidArg)
	}
	switch strings.ToLower(strings.TrimSpace(C.GoString(mode))) {
	case "rule":
		tunnel.SetMode(tunnel.Rule)
	case "global":
		tunnel.SetMode(tunnel.Global)
	case "direct":
		tunnel.SetMode(tunnel.Direct)
	default:
		setLastError("unsupported mode: " + C.GoString(mode))
		return C.int(CodeInvalidArg)
	}
	return C.int(CodeOK)
}

// ClashCoreVersion 返回内核版本（取 Go build info 中的 mihomo 模块版本）。
//
//export ClashCoreVersion
func ClashCoreVersion() *C.char {
	return C.CString(coreVersion())
}

// ClashFreeString 释放上述函数返回的 C 字符串。
//
//export ClashFreeString
func ClashFreeString(p *C.char) {
	if p != nil {
		C.free(unsafe.Pointer(p))
	}
}

func main() {}
