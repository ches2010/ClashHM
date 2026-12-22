# native —— Go 内核桥（M1）

- `third_party/LOCK.json` 记录 mihomo / gVisor 的版本与 commit
- 构建入口：`scripts/build-core.sh`
- 产物：`entry/libs/arm64-v8a/libclash.so`（不入库，由脚本生成）

## 关键事实

- 官方 Go **不支持** `openharmony/arm64` 的 c-shared，必须用 OpenHarmony 版 Go 工具链。
- `mixed` / `gvisor` 协议栈需 gVisor 子模块与 `with_gvisor` 构建标签。
- mihomo 的 GitHub 入口来源待确认（见 docs/technical-plan.md 附录 C.6）。
