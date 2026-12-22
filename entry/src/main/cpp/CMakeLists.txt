cmake_minimum_required(VERSION 3.5.0)
project(clashhm_napi)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
set(LIBS_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a)
set(PREBUILT_DIR ${CMAKE_CURRENT_SOURCE_DIR}/prebuilt/arm64-v8a)

include_directories(${NATIVERENDER_ROOT_PATH})
include_directories(${PREBUILT_DIR})

add_library(clashhm_napi SHARED napi_bridge.cpp)

# libclash.so 由 scripts/build-core.sh 生成，不入库
target_link_libraries(clashhm_napi PUBLIC
  libace_napi.z.so
  libhilog_ndk.z.so
  ${LIBS_DIR}/libclash.so)
