#!/usr/bin/env bash
# 收集本机已编译的第三方库 + 头文件到 ./third_party，用于离线分发/部署。
# 用法：在能联网、且依赖已安装好的机器上运行一次，
#      然后把生成的 third_party/ 整个拷贝到目标机器即可。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INC="$ROOT/third_party/include"
LIB="$ROOT/third_party/lib"
mkdir -p "$INC" "$LIB"

# 拷贝库文件：共享库直接以 ELF DT_SONAME 作为普通文件名拷入 third_party/lib，
# 不创建任何软链接，避免在 core.symlinks=false 的 Git / Windows / zip 环境下软链失效。
# 静态库 (.a) 保持原文件名拷贝；源不存在则跳过并提示。
copy_lib() {
  local desc="$1"; shift
  local found=0 f p base real realbase soname
  for p in "$@"; do
    for f in $p; do
      [[ -e "$f" || -L "$f" ]] || continue
      real="$(readlink -f "$f")"
      [[ -f "$real" ]] || continue
      base="$(basename "$f")"
      realbase="$(basename "$real")"
      if [[ "$realbase" == *.a ]]; then
        [[ -e "$LIB/$base" ]] || cp -L "$real" "$LIB/$base"
      else
        soname="$(readelf -d "$real" 2>/dev/null | sed -n 's/.*Library soname: \[\(.*\)\].*/\1/p' | head -n 1)"
        [[ -n "$soname" ]] || soname="$realbase"
        [[ -e "$LIB/$soname" ]] || cp -L "$real" "$LIB/$soname"
      fi
      found=1
    done
  done
  if ((found == 0)); then
    echo "[skip] $desc（源不存在，请先安装）" >&2
    return 0
  fi
  echo "[ok]   $desc"
}

copy_hdr() {
  local desc="$1" src="$2" dst="$3"
  if [[ ! -e "$src" && ! -L "$src" ]]; then
    echo "[skip] $desc（源不存在，请先安装）" >&2
    return 0
  fi
  rm -rf "$INC/$dst"
  cp -a "$src" "$INC/$dst"
  echo "[ok]   $desc"
}

echo "==> 收集库文件到 $LIB"
copy_lib "glog"          /usr/local/lib/libglog.so*
copy_lib "gtest"         /usr/local/lib/libgtest.a /usr/local/lib/libgtest_main.a
copy_lib "sentencepiece" /usr/local/lib/libsentencepiece.so* /usr/local/lib/libsentencepiece.a
copy_lib "armadillo"     /usr/lib/x86_64-linux-gnu/libarmadillo.so*
# openblas/lapack/blas 只收共享库（静态 .a 单个 60MB+，项目未使用）
copy_lib "openblas"      /usr/lib/x86_64-linux-gnu/libopenblas.so*
copy_lib "lapack"        /usr/lib/x86_64-linux-gnu/liblapack.so*
copy_lib "arpack"        /usr/lib/x86_64-linux-gnu/libarpack.so*
copy_lib "superlu"       /usr/lib/x86_64-linux-gnu/libsuperlu.so*
copy_lib "blas"          /usr/lib/x86_64-linux-gnu/libblas.so*
# openblas / lapack / arpack 的底层 Fortran 运行时传递依赖
copy_lib "gfortran"      /usr/lib/x86_64-linux-gnu/libgfortran.so*
copy_lib "quadmath"      /usr/lib/x86_64-linux-gnu/libquadmath.so*

echo "==> 收集头文件到 $INC"
copy_hdr "glog"           /usr/local/include/glog glog
copy_hdr "gtest"          /usr/local/include/gtest gtest
copy_hdr "armadillo"      /usr/include/armadillo armadillo
copy_hdr "armadillo_bits" /usr/include/armadillo_bits armadillo_bits
# sentencepiece_processor.h 等公开头文件依赖同版本 absl 头文件
copy_hdr "absl"           /usr/local/include/absl absl

# sentencepiece 头文件散落在 include 根目录
if ls /usr/local/include/sentencepiece*.h >/dev/null 2>&1; then
  cp -a /usr/local/include/sentencepiece*.h "$INC/"
  echo "[ok]   sentencepiece headers"
else
  echo "[skip] sentencepiece headers（源不存在，请先安装）" >&2
fi

echo
echo "==> 完成，third_party/ 目录结构："
find "$ROOT/third_party" -maxdepth 2 | sort | sed -n '1,60p'
echo
echo "提示：CUDA Toolkit 与显卡驱动是硬依赖，需在目标机器预装（本方案不打包 CUDA）。"
