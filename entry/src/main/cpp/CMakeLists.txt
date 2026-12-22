cmake_minimum_required(VERSION 3.5.0)
project(clashhm_napi)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
set(LIBS_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a)
set(PREBUILT_DIR ${CMAKE_CURRENT_SOURCE_DIR}/prebuilt/arm64-v8a)

include_directories(${NATIVERENDER_ROOT_PATH})
include_directories(${PREBUILT_DIR})

add_library(clashhm_napi SHARED napi_bridge.cpp)

target_link_libraries(clashhm_napi PUBLIC
  libace_napi.z.so
  libhilog_ndk.z.so)

# 有 libclash.so 就链真内核；没有就用 core_stub.cpp（CI 冒烟 / 本地无内核构建）
if(EXISTS ${LIBS_DIR}/libclash.so)
  message(STATUS "ClashHM: libclash.so found -> linking real core")
  target_link_libraries(clashhm_napi PUBLIC ${LIBS_DIR}/libclash.so)
else()
  message(WARNING "ClashHM: libclash.so NOT found -> building with core stub (connect will fail)")
  target_sources(clashhm_napi PRIVATE core_stub.cpp)
endif()
