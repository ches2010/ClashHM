package main

import (
	"encoding/json"
	"errors"
	"strings"
)

// session 对应 docs/technical-plan.md 5.1 的 vpn-command.json
type session struct {
	Version        int    `json:"version"`
	Action         string `json:"action"`
	Stack          string `json:"stack"`
	MTU            int    `json:"mtu"`
	IPv6           bool   `json:"ipv6"`
	ControllerPort int    `json:"controllerPort"`
	Secret         string `json:"secret"`
	ConfigPath     string `json:"configPath"`
	Inet4Address   string `json:"inet4Address"`
	Inet6Address   string `json:"inet6Address"`
	DNSHijack      string `json:"dnsHijack"`
}

const (
	defaultStack          = "system"
	defaultMTU            = 1400
	minMTU                = 1280
	maxMTU                = 9000
	defaultControllerPort = 9090
	minSecretLen          = 16
	defaultDNSHijack      = "172.19.0.2:53"
)

// parseSession 解析并二次校验会话参数（不信任 ArkTS 侧输入）。
func parseSession(raw string) (*session, error) {
	if strings.TrimSpace(raw) == "" {
		return nil, errors.New("empty session")
	}

	var s session
	if err := json.Unmarshal([]byte(raw), &s); err != nil {
		return nil, err
	}

	s.Stack = strings.ToLower(strings.TrimSpace(s.Stack))
	if s.Stack == "" {
		s.Stack = defaultStack
	}
	switch s.Stack {
	case "system", "gvisor", "mixed":
	default:
		return nil, errors.New("unsupported stack: " + s.Stack)
	}

	if s.MTU == 0 {
		s.MTU = defaultMTU
	}
	if s.MTU < minMTU || s.MTU > maxMTU {
		return nil, errors.New("mtu out of range (1280-9000)")
	}

	if s.ControllerPort == 0 {
		s.ControllerPort = defaultControllerPort
	}
	if s.ControllerPort < 1024 || s.ControllerPort > 65535 {
		return nil, errors.New("invalid controller port")
	}

	if len(s.Secret) < minSecretLen {
		return nil, errors.New("secret too short")
	}
	if strings.TrimSpace(s.ConfigPath) == "" {
		return nil, errors.New("configPath is empty")
	}
	if strings.TrimSpace(s.DNSHijack) == "" {
		s.DNSHijack = defaultDNSHijack
	}

	return &s, nil
}
