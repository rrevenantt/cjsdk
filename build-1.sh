#!/bin/bash

# 将本文件放置在黄区镜像仓多仓根目录下

set -e
set -o pipefail

export SDK_NAME=linux-x64 # 或linux-aarch64
# 以下变量仅影响文件名
export CANGJIE_VERSION=1.0.0-dev
export STDX_VERSION=1.0.0-dev


# 配置 git 代理
# 黄区 blue 分支构建 cjc 和 stdx 需要从蓝区拉取 boundscheck-v1.1.16 和 pcre2-10.44-h1 依赖, 因此需要配置 git 代理
# 为了不影响后续拉取黄区/蓝区代码，构建完毕后会将 git 代理回退到执行本脚本前的状态
ORIGIN_GIT_PROXY=$(echo $https_proxy)
set_git_proxy() {
  if [ -z "${ORIGIN_GIT_PROXY:-}" ]; then
    # 账户信息内特殊字符需转移，如原始密ma为 p@ss!word，需转义为：p%40ss%21word。特殊字符转移表：
    # ! -> %21    # -> %23    $ -> %24    & -> %26
    # : -> %3A    / -> %2F    ? -> %3F    空格 -> %20
    GIT_PROXY_USER_NAME="" # w3 账户名
    GIT_PROXY_USER_PWD="" # w3 账户mi码
    if [ -z "${GIT_PROXY_USER_NAME:-}" ] || [ -z "${GIT_PROXY_USER_PWD:-}" ]; then
      echo "构建需要从蓝区拉取依赖，请配置您的 proxy 账户信息..." >&2
      exit -1
    else
      git config --global http.proxy   http://${GIT_PROXY_USER_NAME}:${GIT_PROXY_USER_PWD}@proxy.huawei.com:8080
      git config --global https.proxy https://${GIT_PROXY_USER_NAME}:${GIT_PROXY_USER_PWD}@proxy.huawei.com:8080
      git config --global http.sslVerify false
    fi
  fi
}
# 回退 git 代理配置
roolback_git_proxy() {
  if [ -z "${ORIGIN_GIT_PROXY:-}" ]; then
    git config --global --unset http.proxy
    git config --global --unset https.proxy
	unset https_proxy
	unset http_proxy
  fi
}

PROGNAME=build
export WORKSPACE="$(pwd)"
hw_arch=$(arch)
if [ "$hw_arch" = "" ]; then
    hw_arch="x86_64"
fi
echo "WORKSPACE=${WORKSPACE}; hw_arch=${hw_arch}"


ACTION=""
PRODUCT="all"
BUILD_TYPE="debug"
FORK_NAME=""
OUTPUT_DIR=${WORKSPACE}/out
CJC_OUTPUT_DIR=${OUTPUT_DIR}/cangjiefe
RT_OUTPUT_DIR=${OUTPUT_DIR}/runtime
STD_OUTPUT_DIR=${OUTPUT_DIR}/std
STDX_OUTPUT_DIR=${OUTPUT_DIR}/stdx
CJPM_OUTPUT_DIR=${OUTPUT_DIR}/tools
export CANGJIE_STDX_PATH=${STDX_OUTPUT_DIR}/linux_${hw_arch}_cjnative/static/stdx
export OPENSSL_PATH=/usr/lib/${hw_arch}-linux-gnu

# mkdir -p ${CJC_OUTPUT_DIR}/lib/linux_${hw_arch}_cjnative/
# mkdir -p ${CJC_OUTPUT_DIR}/modules/linux_${hw_arch}_cjnative/
# mkdir -p ${CJC_OUTPUT_DIR}/runtime/lib/linux_${hw_arch}_cjnative/


# 解析命令行参数
until [ $# -eq 0 ]
do
  if [ ${1} = "init" ]; then
    ACTION="init"
    if ! [ -z ${2} ]; then
      FORK_NAME=${2}
    fi
  elif [ ${1} = "build" ]; then
    ACTION="build"
    case ${2:-} in
      cjc|rt|std|stdx|cjpm|all)
        PRODUCT=${2}
        shift ;;
      *) PRODUCT="all" ;;
    esac
  elif [ ${1} = "-t" ]; then
    case ${2} in
      debug|release|relwithdebinfo) BUILD_TYPE=${2} ;;
      *) echo "-t 仅支持 debug、release、relwithdebinfo" >&2; exit -1 ;;
    esac
    shift
  elif [ ${1} = "clean" ]; then
    ACTION="clean"
    case ${2:-} in
      cjc|rt|std|stdx|cjpm|all)
        PRODUCT=${2}
        shift ;;
      *) PRODUCT="all" ;;
    esac
  elif [ ${1} = "help" ]; then
    ACTION="help"
  elif [ ${1} = "test" ]; then
    ACTION="test"
    case ${2:-} in
      llt|hlt)
        PRODUCT=${2}
        shift ;;
      *) PRODUCT="all" ;;
    esac
  else
    echo "不支持的命令行参数：${1}" >&2
    exit -1
  fi
  shift
done

# 帮助系统
show_help() {
  cat <<EOF
$PROGNAME - 构建 cangjie 目标脚本
 
用法:
  $PROGNAME.sh <命令> [命令选项]
 
命令:
  build <value>                指定构建目标
    <value>=cjc                构建 cjc
    <value>=rt                 构建 runtime
    <value>=std                构建 cangjie std 库
    <value>=stdx               构建 cangjie stdx 库
    <value>=cjpm               构建 cangjie cjpm
    <value>=all                构建上述所有目标 (default)
  -t <value>                   构建构建目标的类型
    <value>=debug              (default)
    <value>=release
    <value>=relwithdebinfo
  clean <value>                清除构建产物
    <value>=cjc                清除 cjc
    <value>=rt                 清除 runtime
    <value>=std                清除 cangjie std 库
    <value>=stdx               清除 cangjie stdx 库
    <value>=cjpm               清除 cangjie cjpm 
    <value>=all                清除上述所有产物 (default)
  test <value>                指定构建目标
    <value>=llt                构建 cjc
    <value>=hlt                 构建 runtime
  help                         显示帮助信息
EOF
}

clean_all() {
  cd ${WORKSPACE}/cangjie_compiler
  python3 ${WORKSPACE}/cangjie_compiler/build.py clean

  cd ${WORKSPACE}/cangjie_runtime/runtime
  python3 ${WORKSPACE}/cangjie_runtime/runtime/build.py clean

  cd ${WORKSPACE}/cangjie_runtime/stdlib
  python3 ${WORKSPACE}/cangjie_runtime/stdlib/build.py clean

  cd ${WORKSPACE}/cangjie_stdx/
  python3 ${WORKSPACE}/cangjie_stdx/build.py clean

  cd ${WORKSPACE}/cangjie_tools/cjpm
  python3 build/build.py clean

  rm -rf ${OUTPUT_DIR}
}

# 清除构建产物
clean() {
  case ${1} in
    cjc)
      cd ${WORKSPACE}/cangjie_compiler
      python3 ${WORKSPACE}/cangjie_compiler/build.py clean
      rm -rf ${CJC_OUTPUT_DIR}
      ;;
    rt)
      cd ${WORKSPACE}/cangjie_runtime/runtime
      python3 ${WORKSPACE}/cangjie_runtime/runtime/build.py clean
      rm -rf ${RT_OUTPUT_DIR}
      ;;
    std)
      cd ${WORKSPACE}/cangjie_runtime/stdlib
      python3 ${WORKSPACE}/cangjie_runtime/stdlib/build.py clean
      ;;
    stdx)
      cd ${WORKSPACE}/cangjie_stdx/
      python3 ${WORKSPACE}/cangjie_stdx/build.py clean
      ;;
    cjpm)
      cd ${WORKSPACE}/cangjie_tools/cjpm
      python3 build/build.py clean
      ;;
    all) clean_all ;;
    *) echo "clean 仅支持 cjc、rt、std、stdx、all" >&2; exit -1 ;;
  esac
}

# 构建 cangjie cjc，如果 cjc 已经构建过，则增量构建 cjc
build_cjc() {
  if [ ! -d "${WORKSPACE}/cangjie_compiler/build/build" ]; then
    python3 ${WORKSPACE}/cangjie_compiler/build.py build -t ${BUILD_TYPE} --no-tests
    python3 ${WORKSPACE}/cangjie_compiler/build.py install --prefix ${CJC_OUTPUT_DIR}
    return 0
  fi

  cd ${WORKSPACE}/cangjie_compiler/build/build
  result=$?
  if [ ${result} = 0 ]; then
    ninja all
    result=$?
  fi

  if [ ! ${result} = 0 ]; then
    echo "增量构建 cjc 失败，5秒内按任意键退出，否则执行全量构建..."
    if read -t 5 -n 1 -s -r; then
      python3 ${WORKSPACE}/cangjie_compiler/build.py clean
      python3 ${WORKSPACE}/cangjie_compiler/build.py build -t ${BUILD_TYPE} --no-tests
      result=$?
    fi
  fi

  if [ ${result} -eq 0 ]; then
    python3 ${WORKSPACE}/cangjie_compiler/build.py install --prefix ${CJC_OUTPUT_DIR}
  fi
  return ${result}
}

# 构建 cangjie rt
build_rt() {
  cd ${WORKSPACE}/cangjie_runtime/runtime
  python3 ${WORKSPACE}/cangjie_runtime/runtime/build.py build -t ${BUILD_TYPE} -v ${CANGJIE_VERSION} --prefix ${RT_OUTPUT_DIR}/common
  python3 ${WORKSPACE}/cangjie_runtime/runtime/build.py install
  cp -rf ${RT_OUTPUT_DIR}/common/linux_${BUILD_TYPE}_${hw_arch}/{lib,runtime} ${CJC_OUTPUT_DIR}
}

# 构建 cangjie std
build_std() {
  source ${CJC_OUTPUT_DIR}/envsetup.sh
  cd ${WORKSPACE}/cangjie_runtime/stdlib
  python3 ${WORKSPACE}/cangjie_runtime/stdlib/build.py build -t ${BUILD_TYPE} --target-lib=${RT_OUTPUT_DIR}
  python3 ${WORKSPACE}/cangjie_runtime/stdlib/build.py install --prefix ${CJC_OUTPUT_DIR}

  # cp -rf ${RT_OUTPUT_DIR}/common/linux_${BUILD_TYPE}_x86_64/{lib,runtime} ${CJC_OUTPUT_DIR}
  # cp -rf ${STD_OUTPUT_DIR}/runtime/lib/linux_x86_64_cjnative/*  ${CJC_OUTPUT_DIR}/runtime/lib/linux_x86_64_cjnative/
  # cp -rf ${STD_OUTPUT_DIR}/lib ${CJC_OUTPUT_DIR}
  # cp -rf ${STD_OUTPUT_DIR}/modules ${CJC_OUTPUT_DIR}
}

# 构建 cangjie stdx
build_stdx() {
  source ${CJC_OUTPUT_DIR}/envsetup.sh
  cd ${WORKSPACE}/cangjie_stdx/
  python3 build.py build -t ${BUILD_TYPE} --include=${CJC_OUTPUT_DIR}/include --target-lib=$OPENSSL_PATH
  python3 build.py install --prefix ${STDX_OUTPUT_DIR}

  cp -rf ${STDX_OUTPUT_DIR}/* ${CJC_OUTPUT_DIR}
}

# 构建 cangjie cjpm
build_cjpm() {

  source ${CJC_OUTPUT_DIR}/envsetup.sh
  cd ${WORKSPACE}/cangjie_tools/cjpm
  python3 build/build.py build -t ${BUILD_TYPE}
  python3 build/build.py install --prefix ${CJPM_OUTPUT_DIR}
  cp -rf ${CJPM_OUTPUT_DIR}/* ${CJC_OUTPUT_DIR}/tools/bin/
}


# 构建目标
build() {
  case ${1} in
    cjc) build_cjc ;;
    rt) build_rt ;;
    std) build_std ;;
    stdx) build_stdx ;;
    cjpm) build_cjpm ;;
    all)
      build_cjc
      build_rt
      build_std
      build_stdx
      build_cjpm
      ;;
  esac
}

test() {
  case ${1} in
    llt) 
      source ${CJC_OUTPUT_DIR}/envsetup.sh
      python3 cangjie_test_framework/main.py --test_cfg=cangjie_test/testsuites/LLT/configs/cjnative/cjnative_test.cfg --test_list=cangjie_test/testsuites/LLT/cjnative_testlist -pFAIL --fail-verbose -j12 --timeout=180 cangjie_test/testsuites/LLT/API/std/unittest
    ;;
    hlt)
      source ${CJC_OUTPUT_DIR}/envsetup.sh
      python3 cangjie_test_framework/main.py --test_cfg=cangjie_test/testsuites/HLT/configs/cjnative/cangjie2cjnative_linux_x86_test_O2.cfg --test_list=cangjie_test/testsuites/HLT/testlist -pFAIL --fail-verbose -j12 --timeout=180 cangjie_test/testsuites/HLT/API/std/unittest/
    ;;
  esac
}

init_repos() {
  for repo in cangjie_compiler cangjie_runtime cangjie_stdx cangjie_test cangjie_test_framework cangjie_docs cangjie_tools; do
    git clone https://gitcode.com/Cangjie/${repo}.git;
    if ! [ -z ${FORK_NAME} ]; then
      cd ${repo}
      git remote rename origin upstream
      git remote add origin https://gitcode.com/${FORK_NAME}/${repo}.git
      git fetch
      cd ..
    fi
  done
}

echo "ACTION=${ACTION}"
if [ "${ACTION}" = "help" ]; then
  show_help
  exit 0
elif [ "${ACTION}" = "init" ]; then
  init_repos
  exit 0
elif [ "${ACTION}" = "clean" ]; then
  echo "PRODUCT=${PRODUCT}"
  clean ${PRODUCT}
  exit 0
elif [ "${ACTION}" = "test" ]; then
  echo "PRODUCT=${PRODUCT}"
  test ${PRODUCT}
  exit 0
elif [ "${ACTION}" = "build" ]; then
#  trap roolback_git_proxy INT TERM EXIT # 捕获EXIT信号后执行 roolback_git_proxy（脚本正常/异常退出时均会触发）
#  set_git_proxy
  echo "PRODUCT=${PRODUCT}, BUILD_TYPE=${BUILD_TYPE}, OUTPUT_DIR=${OUTPUT_DIR}"
  build ${PRODUCT} ${BUILD_TYPE}
else
  echo "你想做什么？build？clean？"
  show_help
fi
