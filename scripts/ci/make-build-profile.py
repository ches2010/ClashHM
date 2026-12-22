#!/usr/bin/env python3
"""从 build-profile.example.json5 生成未签名 CI 构建用的 build-profile.json5。"""
import pathlib
import re

src = pathlib.Path('build-profile.example.json5')
dst = pathlib.Path('build-profile.json5')
text = src.read_text(encoding='utf-8')
# 去掉 signingConfig 指向（signingConfigs 为空时 hvigor 会报错）
text = re.sub(r'^\s*"signingConfig"\s*:\s*"[^"]*"\s*,\s*$', '', text, flags=re.M)
dst.write_text(text, encoding='utf-8')
print('wrote', dst, len(text))
