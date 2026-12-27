if (MSVC)
    # Setting this to true brakes Visual Studio builds.
    set(CUDA_ATTACH_VS_BUILD_RULE_TO_CUDA_FILE OFF CACHE BOOL "CUDA_ATTACH_VS_BUILD_RULE_TO_CUDA_FILE")
endif ()

if (CMAKE_VERSION VERSION_GREATER_EQUAL 3.11)
    include(CheckLanguage)
    check_language(CUDA)
    if (CMAKE_CUDA_COMPILER)
        enable_language(CUDA)

        if (CMAKE_VERSION VERSION_GREATER_EQUAL 3.17)
            find_package(CUDAToolkit QUIET)
            set(CUDA_TOOLKIT_INCLUDE ${CUDAToolkit_INCLUDE_DIRS})
        else ()
            set(CUDA_FIND_QUIETLY TRUE)
            find_package(CUDA 9.0)
        endif ()

        set(CUDA_FOUND TRUE)
        set(CUDA_VERSION_STRING ${CMAKE_CUDA_COMPILER_VERSION})
    else ()
        message(STATUS "No CUDA compiler found")
    endif ()
else ()
    set(CUDA_FIND_QUIETLY TRUE)
    find_package(CUDA 9.0)
endif ()

if (CUDA_FOUND)
    message(STATUS "Found CUDA Toolkit v${CUDA_VERSION_STRING}")

    # 优先级：
    # 1. 用户显式传入 -DCMAKE_CUDA_ARCHITECTURES=... 或环境变量 CUDAARCHS
    # 2. 本机存在可用 NVIDIA GPU 时，通过 nvidia-smi 自动探测计算能力（兼容 Ada 89 / Hopper 90 等）
    # 3. 无物理 GPU 环境（本机无卡、WSL、Docker 构建、AutoDL 无卡模式）时，按 nvcc 版本回退到主流架构
    if (NOT CMAKE_CUDA_ARCHITECTURES AND DEFINED ENV{CUDAARCHS} AND NOT "$ENV{CUDAARCHS}" STREQUAL "")
        set(CMAKE_CUDA_ARCHITECTURES "$ENV{CUDAARCHS}")
    endif ()

    if (NOT CMAKE_CUDA_ARCHITECTURES)
        set(CUDA_ARCH_LIST "")
        find_program(NVIDIA_SMI_EXECUTABLE nvidia-smi)
        if (NVIDIA_SMI_EXECUTABLE)
            execute_process(
                COMMAND ${NVIDIA_SMI_EXECUTABLE} --query-gpu=compute_cap --format=csv,noheader
                RESULT_VARIABLE NVIDIA_SMI_RESULT
                OUTPUT_VARIABLE NVIDIA_SMI_OUTPUT
                ERROR_QUIET
                OUTPUT_STRIP_TRAILING_WHITESPACE
            )
            if (NVIDIA_SMI_RESULT EQUAL 0 AND NOT "${NVIDIA_SMI_OUTPUT}" STREQUAL "")
                string(REPLACE "\r\n" "\n" NVIDIA_SMI_OUTPUT "${NVIDIA_SMI_OUTPUT}")
                string(REPLACE "\n" ";" NVIDIA_SMI_LINES "${NVIDIA_SMI_OUTPUT}")
                foreach (GPU_CC ${NVIDIA_SMI_LINES})
                    string(STRIP "${GPU_CC}" GPU_CC)
                    if (GPU_CC MATCHES "^[0-9]+\\.[0-9]+$")
                        string(REPLACE "." "" GPU_ARCH "${GPU_CC}")
                        list(APPEND CUDA_ARCH_LIST "${GPU_ARCH}")
                    endif ()
                endforeach ()
                if (CUDA_ARCH_LIST)
                    list(REMOVE_DUPLICATES CUDA_ARCH_LIST)
                endif ()
            endif ()
        endif ()

        if (NOT CUDA_ARCH_LIST)
            if (CUDA_VERSION_STRING VERSION_GREATER_EQUAL "11.8")
                set(CUDA_ARCH_LIST 75 80 86 89 90)
            elseif (CUDA_VERSION_STRING VERSION_GREATER_EQUAL "11.1")
                set(CUDA_ARCH_LIST 75 80 86)
            elseif (CUDA_VERSION_STRING VERSION_GREATER_EQUAL "11.0")
                set(CUDA_ARCH_LIST 75 80)
            else ()
                set(CUDA_ARCH_LIST 70 75)
            endif ()
            message(STATUS "No physical NVIDIA GPU detected; falling back to default CUDA architectures for CUDA ${CUDA_VERSION_STRING}: ${CUDA_ARCH_LIST}")
        endif ()

        set(CMAKE_CUDA_ARCHITECTURES ${CUDA_ARCH_LIST})
    endif ()
    message(STATUS "CMAKE_CUDA_ARCHITECTURES: ${CMAKE_CUDA_ARCHITECTURES}")

    if (DEFINED CMAKE_CUDA_COMPILER_LIBRARY_ROOT_FROM_NVVMIR_LIBRARY_DIR)
        set(CMAKE_CUDA_COMPILER_LIBRARY_ROOT "${CMAKE_CUDA_COMPILER_LIBRARY_ROOT_FROM_NVVMIR_LIBRARY_DIR}")
    elseif (EXISTS "${CMAKE_CUDA_COMPILER_TOOLKIT_ROOT}/nvvm/libdevice")
        set(CMAKE_CUDA_COMPILER_LIBRARY_ROOT "${CMAKE_CUDA_COMPILER_TOOLKIT_ROOT}")
    elseif (CMAKE_SYSROOT_LINK AND EXISTS "${CMAKE_SYSROOT_LINK}/usr/lib/cuda/nvvm/libdevice")
        set(CMAKE_CUDA_COMPILER_LIBRARY_ROOT "${CMAKE_SYSROOT_LINK}/usr/lib/cuda")
    elseif (EXISTS "${CMAKE_SYSROOT}/usr/lib/cuda/nvvm/libdevice")
        set(CMAKE_CUDA_COMPILER_LIBRARY_ROOT "${CMAKE_SYSROOT}/usr/lib/cuda")
    else ()
        message(FATAL_ERROR "Couldn't find CUDA library root.")
    endif ()
    unset(CMAKE_CUDA_COMPILER_LIBRARY_ROOT_FROM_NVVMIR_LIBRARY_DIR)
else ()
    message(STATUS "CUDA was not found.")
endif ()