# 离线依赖方案：使用 third_party/ 下的预编译第三方库。
# 由 scripts/collect_deps.sh 在能联网、依赖已装好的机器上生成，
# 把整个 third_party/ 目录拷贝到目标机器即可，无需联网或手动安装依赖。

set(THIRD_PARTY_DIR "${PROJECT_SOURCE_DIR}/third_party")
set(THIRD_PARTY_INCLUDE_DIR "${THIRD_PARTY_DIR}/include")
set(THIRD_PARTY_LIB_DIR "${THIRD_PARTY_DIR}/lib")

if(NOT EXISTS "${THIRD_PARTY_LIB_DIR}")
  message(FATAL_ERROR
    "third_party/lib 不存在。请在能联网的机器上运行 scripts/collect_deps.sh 生成，"
    "或使用 -DUSE_THIRD_PARTY=OFF 走系统/CPM 依赖。")
endif()

link_directories("${THIRD_PARTY_LIB_DIR}")

# 供 CMakeLists.txt 中 target_include_directories 使用的变量
set(glog_INCLUDE_DIR "${THIRD_PARTY_INCLUDE_DIR}")
set(GTest_INCLUDE_DIR "${THIRD_PARTY_INCLUDE_DIR}")
set(Armadillo_INCLUDE_DIR "${THIRD_PARTY_INCLUDE_DIR}")

# glog (0.7+ 要求定义 GLOG_USE_GLOG_EXPORT 宏以正确引入 glog/export.h)
add_library(glog::glog SHARED IMPORTED)
set_target_properties(glog::glog PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libglog.so.3"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}"
  INTERFACE_COMPILE_DEFINITIONS "GLOG_USE_GLOG_EXPORT")

# GTest（静态库）
add_library(GTest::gtest STATIC IMPORTED)
set_target_properties(GTest::gtest PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libgtest.a"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")
add_library(GTest::gtest_main STATIC IMPORTED)
set_target_properties(GTest::gtest_main PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libgtest_main.a"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")

# 主 CMakeLists 使用裸名 gtest / gtest_main
add_library(gtest STATIC IMPORTED)
set_target_properties(gtest PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libgtest.a"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")
add_library(gtest_main STATIC IMPORTED)
set_target_properties(gtest_main PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libgtest_main.a"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")

# sentencepiece
add_library(sentencepiece SHARED IMPORTED)
set_target_properties(sentencepiece PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libsentencepiece.so.0"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")

# armadillo（header-only，其 .so 用于串联 BLAS/LAPACK 后端）
add_library(armadillo SHARED IMPORTED)
set_target_properties(armadillo PROPERTIES
  IMPORTED_LOCATION "${THIRD_PARTY_LIB_DIR}/libarmadillo.so.15"
  INTERFACE_INCLUDE_DIRECTORIES "${THIRD_PARTY_INCLUDE_DIR}")

# 运行时 rpath：让可执行文件自动到 third_party/lib 加载 .so，
# 免去设置 LD_LIBRARY_PATH。
set(CMAKE_BUILD_RPATH "${THIRD_PARTY_LIB_DIR}")
set(CMAKE_INSTALL_RPATH "$ORIGIN/../third_party/lib")

# Linux 默认写入 DT_RUNPATH（不向间接依赖传递），导致 libarmadillo.so 找不到同目录的
# libopenblas.so.0 / libarpack.so.2 / libsuperlu.so.5；改写为可传递的 DT_RPATH。
if(UNIX AND NOT APPLE)
  set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -Wl,--disable-new-dtags")
  set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -Wl,--disable-new-dtags")
endif()
