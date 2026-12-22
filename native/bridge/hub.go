package main

import (
	"net"
	"os"
	"path/filepath"
	"runtime/debug"
	"strconv"

	"github.com/metacubex/mihomo/config"
	mconst "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub"
)

// applyConfigFile 读取 YAML → 补运行时字段 → 交给内核生效。
// 说明：TUN 由 startTun(session, fd) 单独创建，所以这里强制关闭配置里的 tun；
// controller 只监听回环，secret 由会话下发。
func applyConfigFile(s *session) error {
	// mihomo 的 geo 数据（geoip.metadb / geosite.dat）与缓存都放在 home dir。
	// 把它指向 runtime.yaml 所在目录：App 已把 geo 数据随包解压到该目录，
	// 否则连接瞬间 TUN 已接管而内核 DNS 未就绪，联网下载 geo 会 dns resolve failed。
	mconst.SetHomeDir(filepath.Dir(s.ConfigPath))

	data, err := os.ReadFile(s.ConfigPath)
	if err != nil {
		return err
	}
	raw, err := config.UnmarshalRawConfig(data)
	if err != nil {
		return err
	}

	raw.ExternalController = net.JoinHostPort("127.0.0.1", strconv.Itoa(s.ControllerPort))
	raw.Secret = s.Secret
	raw.Tun.Enable = false

	cfg, err := config.ParseRawConfig(raw)
	if err != nil {
		return err
	}
	hub.ApplyConfig(cfg)
	return nil
}

// unloadConfig 应用空配置，释放监听端口与连接。
func unloadConfig() {
	cfg, err := config.Parse([]byte{})
	if err != nil {
		return
	}
	hub.ApplyConfig(cfg)
}

// validateConfigFile 与 applyConfigFile 同一套解析路径，但不生效。
func validateConfigFile(path string) (bool, string) {
	data, err := os.ReadFile(path)
	if err != nil {
		return false, err.Error()
	}
	raw, err := config.UnmarshalRawConfig(data)
	if err != nil {
		return false, err.Error()
	}
	if _, err := config.ParseRawConfig(raw); err != nil {
		return false, err.Error()
	}
	return true, ""
}

func coreVersion() string {
	if bi, ok := debug.ReadBuildInfo(); ok {
		for _, dep := range bi.Deps {
			if dep.Path == "github.com/metacubex/mihomo" && dep.Version != "" {
				return "mihomo " + dep.Version
			}
		}
	}
	return "mihomo unknown"
}
