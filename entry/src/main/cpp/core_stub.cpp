#include <cstdlib>
#include <cstring>

// 当 entry/libs/arm64-v8a/libclash.so 不存在时由 CMake 编入（仅用于 CI/UI 冒烟）。
// 此时连接会以「内核启动失败，返回码 3」结束，属预期行为。
extern "C" {
int ClashStartVpn(char *sessionJson, int fd) {
    (void)sessionJson;
    (void)fd;
    return 3;  // CONFIG_FAILED / core stub
}
int ClashStopVpn(void) { return 0; }
int ClashReloadConfig(void) { return 5; }
char *ClashValidateConfig(char *yamlPath) {
    (void)yamlPath;
    return strdup("{\"ok\":false,\"message\":\"core stub: libclash.so not built\"}");
}
char *ClashCoreVersion(void) { return strdup("stub-no-core"); }
void ClashFreeString(char *p) { free(p); }
}
