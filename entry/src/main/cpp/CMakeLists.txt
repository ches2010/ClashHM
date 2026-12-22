cmake_minimum_required(VERSION 3.5.0)
project(clashhm_napi)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
set(LIBS_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a)

include_directories(${NATIVERENDER_ROOT_PATH})

add_library(clashhm_napi SHARED napi_bridge.cpp)

target_link_libraries(clashhm_napi PUBLIC
  libace_napi.z.so
  libhilog_ndk.z.so
  ${LIBS_DIR}/libclash.so)
