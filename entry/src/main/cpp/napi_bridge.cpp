#include <string>
#include <cstdlib>
#include "napi/native_api.h"

// Go c-shared（entry/libs/arm64-v8a/libclash.so）导出的符号
extern "C" {
int ClashStartVpn(const char *sessionJson, int fd);
int ClashStopVpn(void);
int ClashReloadConfig(void);
int ClashSetMode(const char *mode);
char *ClashValidateConfig(const char *yamlPath);
char *ClashCoreVersion(void);
char *ClashLastError(void);
void ClashFreeString(char *p);
}

namespace {

std::string ReadString(napi_env env, napi_value value) {
    size_t len = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &len) != napi_ok) {
        return "";
    }
    std::string buf(len, '\0');
    size_t copied = 0;
    napi_get_value_string_utf8(env, value, &buf[0], len + 1, &copied);
    buf.resize(copied);
    return buf;
}

napi_value ToInt32(napi_env env, int32_t v) {
    napi_value out = nullptr;
    napi_create_int32(env, v, &out);
    return out;
}

napi_value ToString(napi_env env, const std::string &s) {
    napi_value out = nullptr;
    napi_create_string_utf8(env, s.c_str(), s.size(), &out);
    return out;
}

napi_value JsStartVpn(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 2) {
        return ToInt32(env, 1);  // CodeInvalidArg
    }
    std::string session = ReadString(env, args[0]);
    int32_t fd = -1;
    napi_get_value_int32(env, args[1], &fd);
    return ToInt32(env, ClashStartVpn(session.data(), fd));
}

napi_value JsStopVpn(napi_env env, napi_callback_info info) {
    (void)info;
    return ToInt32(env, ClashStopVpn());
}

napi_value JsReloadConfig(napi_env env, napi_callback_info info) {
    (void)info;
    return ToInt32(env, ClashReloadConfig());
}

napi_value JsValidateConfig(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 1) {
        return ToString(env, "{\"ok\":false,\"message\":\"missing path\"}");
    }
    std::string path = ReadString(env, args[0]);
    char *res = ClashValidateConfig(path.data());
    std::string out = res ? std::string(res) : std::string("{\"ok\":false}");
    if (res) {
        ClashFreeString(res);
    }
    return ToString(env, out);
}

napi_value JsSetMode(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 1) {
        return ToInt32(env, 1);
    }
    std::string mode = ReadString(env, args[0]);
    return ToInt32(env, ClashSetMode(mode.c_str()));
}

napi_value JsLastError(napi_env env, napi_callback_info info) {
    (void)info;
    char *res = ClashLastError();
    std::string out = res ? std::string(res) : std::string("");
    if (res) {
        ClashFreeString(res);
    }
    return ToString(env, out);
}

napi_value JsVersion(napi_env env, napi_callback_info info) {
    (void)info;
    char *res = ClashCoreVersion();
    std::string out = res ? std::string(res) : std::string("unknown");
    if (res) {
        ClashFreeString(res);
    }
    return ToString(env, out);
}

}  // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        {"startVpn", nullptr, JsStartVpn, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopVpn", nullptr, JsStopVpn, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"reloadConfig", nullptr, JsReloadConfig, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"validateConfig", nullptr, JsValidateConfig, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"version", nullptr, JsVersion, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"lastError", nullptr, JsLastError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setMode", nullptr, JsSetMode, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module clashhmModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "clashhm_napi",
    .nm_priv = (void *)0,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterClashHmModule(void) {
    napi_module_register(&clashhmModule);
}
