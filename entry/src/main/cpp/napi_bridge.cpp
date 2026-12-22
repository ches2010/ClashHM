#include "napi/native_api.h"

// M0 占位：仅导出 coreVersion；其余接口见 docs/technical-plan.md 4.1
static napi_value CoreVersion(napi_env env, napi_callback_info info) {
    napi_value result = nullptr;
    napi_create_string_utf8(env, "M0-placeholder", NAPI_AUTO_LENGTH, &result);
    return result;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        {"coreVersion", nullptr, CoreVersion, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module demoModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "clashhm_napi",
    .nm_priv = (void *)0,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterModule(void) {
    napi_module_register(&demoModule);
}
