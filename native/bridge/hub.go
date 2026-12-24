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
var lastHomeDir string

func diagHomeDir() string {
	return lastHomeDir
}

func applyConfigFile(s *session) error {
	// mihomo 的 geo 数据（geoip.metadb / geosite.dat）与缓存都放在 home dir。
	// 把它指向 runtime.yaml 所在目录：App 已把 geo 数据随包解压到该目录，
	// 否则连接瞬间 TUN 已接管而内核 DNS 未就绪，联网下载 geo 会 dns resolve failed。
	lastHomeDir = filepath.Dir(s.ConfigPath)
	mconst.SetHomeDir(lastHomeDir)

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

	// 订阅配置常常没有 dns 段（mihomo 默认 dns.enable=false）。此时 VPN 会把
	// 系统 DNS 劫持到 s.DNSHijack（172.19.0.2:53），sing_tun 转交内部 resolver，
	// 但 DNS 模块没启用 → 无人应答，表现就是应用内 “Failed to resolve the host name”。
	// 因此这里强制启用 DNS；nameserver 缺省时给纯 IP 的公共解析。
	if !raw.DNS.Enable {
		raw.DNS.Enable = true
		raw.DNS.EnhancedMode = mconst.DNSFakeIP
		if raw.DNS.FakeIPRange == "" {
			raw.DNS.FakeIPRange = "198.18.0.1/16"
		}
		if len(raw.DNS.NameServer) == 0 {
			raw.DNS.NameServer = []string{"223.5.5.5", "119.29.29.29"}
		}
		if len(raw.DNS.DefaultNameserver) == 0 {
			raw.DNS.DefaultNameserver = []string{"223.5.5.5", "119.29.29.29"}
		}
	}

	// D-16：把 fake-ip 映射持久化到 cache.db。否则重连/重启后 FakeIPPool 是空的，
	// 应用侧仍缓存着上次分配的 198.18.x.x，新建连接会报
	// "fake DNS record 198.18.x.x missing" 并 sniff 失败（拿不到域名）。
	if raw.DNS.EnhancedMode == mconst.DNSFakeIP {
		raw.Profile.StoreFakeIP = true
	}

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
