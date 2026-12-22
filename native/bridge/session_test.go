package main

import "testing"

func TestParseSessionDefaults(t *testing.T) {
	s, err := parseSession(`{"configPath":"/data/x/config.yaml","secret":"0123456789abcdef"}`)
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if s.Stack != "system" || s.MTU != 1400 || s.ControllerPort != 9090 {
		t.Fatalf("unexpected defaults: %+v", s)
	}
}

func TestParseSessionRejectsBadInput(t *testing.T) {
	cases := []string{
		``,
		`{"configPath":"/a.yaml","secret":"short"}`,
		`{"configPath":"/a.yaml","secret":"0123456789abcdef","mtu":100}`,
		`{"configPath":"/a.yaml","secret":"0123456789abcdef","stack":"lwip"}`,
		`{"secret":"0123456789abcdef"}`,
	}
	for _, c := range cases {
		if _, err := parseSession(c); err == nil {
			t.Fatalf("expected error for %q", c)
		}
	}
}
