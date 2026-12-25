cmake_minimum_required(VERSION 3.5.0)
project(prism_net)

# 刻意不链接 libhttp_interceptor.so：
# 该库从 API 24 才存在，直接链会形成 DT_NEEDED，导致 API 23 设备加载本 .so 失败、
# 甚至影响宿主启动。运行时用 dlopen/dlsym 按需解析，低版本优雅降级。
add_library(prism_net SHARED prism_net_interceptor.cpp)

target_link_libraries(prism_net PUBLIC libace_napi.z.so)
