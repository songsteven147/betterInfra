#!/usr/bin/env bash
# 收集本机已编译的第三方库 + 头文件到 ./third_party，用于离线分发/部署。
# 用法：在能联网、且依赖已安装好的机器上运行一次，
#      然后把生成的 third_party/ 整个拷贝到目标机器即可。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INC="$ROOT/third_party/include"
LIB="$ROOT/third_party/lib"
mkdir -p "$INC" "$LIB"

# 拷贝库文件：解析软链后把真实内容拷进 third_party/lib，
# 别名（如 libfoo.so -> libfoo.so.1）在 third_party/lib 内重建为相对软链，
# 避免带入指向 /etc/alternatives 等外部路径的绝对软链。源不存在则跳过并提示。
copy_lib() {
  local desc="$1"; shift
  local found=0 f p base real realbase
  for p in "$@"; do
    for f in $p; do
      [[ -e "$f" || -L "$f" ]] || continue
      real="$(readlink -f "$f")"
      [[ -f "$real" ]] || continue
      base="$(basename "$f")"
      realbase="$(basename "$real")"
      if [[ "$base" != "$realbase" ]]; then
        [[ -e "$LIB/$realbase" ]] || cp -L "$real" "$LIB/$realbase"
        ln -sfn "$realbase" "$LIB/$base"
      else
        cp -L "$real" "$LIB/$base"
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
