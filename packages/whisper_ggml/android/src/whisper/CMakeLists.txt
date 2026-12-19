# The Flutter tooling requires that developers have CMake 3.10 or later
# installed. You should not increase this version, as doing so will cause
# the plugin to fail to compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.10)

project(whisper_flutter_library LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(W ${CMAKE_CURRENT_SOURCE_DIR}/whisper.cpp)

# Vendored whisper.cpp v1.9.5: CPU backend, plus OpenCL on arm64 (below). The arch/ sources are
# internally guarded per architecture, so compiling arm + x86 on every ABI
# is safe; the wrong-arch files compile to nothing.
file(GLOB GGML_SRC
    ${W}/ggml/src/*.c
    ${W}/ggml/src/*.cpp
    ${W}/ggml/src/ggml-cpu/*.c
    ${W}/ggml/src/ggml-cpu/*.cpp
    ${W}/ggml/src/ggml-cpu/arch/arm/*.c
    ${W}/ggml/src/ggml-cpu/arch/arm/*.cpp
    ${W}/ggml/src/ggml-cpu/arch/x86/*.c
    ${W}/ggml/src/ggml-cpu/arch/x86/*.cpp
    ${W}/ggml/src/ggml-cpu/amx/*.cpp
    ${W}/ggml/src/ggml-cpu/tiled/*.cpp
)

add_library(whisper STATIC ${GGML_SRC}
    ${W}/src/whisper.cpp
    # stubbed out except on Apple arm64; whisper.cpp always references it
    ${W}/src/aneforge/whisper-aneforge.cpp)
target_include_directories(whisper PUBLIC
    ${W}/include
    ${W}/ggml/include
    ${W}/ggml/src
    ${W}/ggml/src/ggml-cpu
    ${W}/src
)
target_compile_definitions(whisper PUBLIC GGML_USE_CPU)
# Bionic gates cpu_set_t / CPU_ZERO / sched_setaffinity (used by ggml's
# Android thread-affinity code since v1.9.3) behind _GNU_SOURCE; upstream
# ggml defines it for Linux and Android alike.
target_compile_definitions(whisper PRIVATE _GNU_SOURCE)
# Upstream generates these from git; we vendor a fixed release.
# (GGML_VERSION/GGML_COMMIT live in the vendored ggml/src/ggml-version.h.)
target_compile_definitions(whisper PRIVATE
    WHISPER_VERSION="1.9.5"
)
# No -march override: the previous armv8.2-a+fp16 flags SIGILLed on
# armv8.0 devices (issue #15). Baseline armv8-a runs everywhere.
target_compile_options(whisper PRIVATE -O3 -ffunction-sections -fdata-sections)
# whisper_ggml patch: arm64 uses dot-product, FP16 and int8-matmul
# instructions (ARMv8.2+dotprod, i8mm: Snapdragon 8 Gen 1 / 2022 and newer).
# ggml's quantized matmuls are several times faster with them; the
# baseline armv8-a build above leaves them unused.
if(ANDROID_ABI STREQUAL "arm64-v8a")
    target_compile_options(whisper PRIVATE -march=armv8.2-a+dotprod+fp16+i8mm)
endif()

# --- OpenCL GPU backend (arm64 only, tuned for Qualcomm Adreno) -------------
# whisper.cpp v1.9.5 ggml-opencl sources, kernels embedded as C strings.
# We link against a stub libOpenCL.so built outside the CMake target graph,
# so it is NOT packaged; at runtime the device's /vendor/lib64/libOpenCL.so
# (a public vendor library, declared via <uses-native-library>) is used.
if(ANDROID_ABI STREQUAL "arm64-v8a")
    set(CL ${W}/ggml/src/ggml-opencl)
    set(CL_GEN ${CMAKE_CURRENT_BINARY_DIR}/opencl-kernels)
    set(CL_STUB_DIR ${CMAKE_CURRENT_BINARY_DIR}/opencl-stub)
    file(MAKE_DIRECTORY ${CL_GEN} ${CL_STUB_DIR})
    find_package(Python3 REQUIRED COMPONENTS Interpreter)

    file(GLOB CL_KERNELS ${CL}/kernels/*.cl)
    set(CL_KERNEL_HEADERS)
    foreach(K ${CL_KERNELS})
        get_filename_component(KN ${K} NAME)
        add_custom_command(
            OUTPUT ${CL_GEN}/${KN}.h
            COMMAND ${Python3_EXECUTABLE} ${CL}/kernels/embed_kernel.py ${K} ${CL_GEN}/${KN}.h
            DEPENDS ${K} ${CL}/kernels/embed_kernel.py)
        list(APPEND CL_KERNEL_HEADERS ${CL_GEN}/${KN}.h)
    endforeach()

    execute_process(
        COMMAND ${CMAKE_C_COMPILER} --target=${CMAKE_C_COMPILER_TARGET}
                --sysroot=${CMAKE_SYSROOT} -shared -fPIC -nostdlib
                -Wl,-soname,libOpenCL.so
                -o ${CL_STUB_DIR}/libOpenCL.so
                ${CMAKE_CURRENT_SOURCE_DIR}/opencl/opencl_stub.c
        RESULT_VARIABLE CL_STUB_RESULT)
    if(NOT CL_STUB_RESULT EQUAL 0)
        message(FATAL_ERROR "building the OpenCL link stub failed")
    endif()

    target_sources(whisper PRIVATE
        ${CL}/ggml-opencl.cpp ${CL}/cl-program-cache.cpp ${CL_KERNEL_HEADERS})
    target_include_directories(whisper PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/opencl/include ${CL_GEN})
    target_compile_definitions(whisper PUBLIC GGML_USE_OPENCL)
    target_compile_definitions(whisper PRIVATE
        GGML_OPENCL_SOA_Q GGML_OPENCL_EMBED_KERNELS
        GGML_OPENCL_USE_ADRENO_KERNELS GGML_OPENCL_TARGET_VERSION=300
        CL_TARGET_OPENCL_VERSION=300)
    set(WHISPER_OPENCL_LIB ${CL_STUB_DIR}/libOpenCL.so)
endif()

add_library(whisper_flutter SHARED main.cpp)
set_target_properties(whisper_flutter PROPERTIES OUTPUT_NAME "whisper")
target_compile_definitions(whisper_flutter PUBLIC DART_SHARED_LIB)
target_compile_options(whisper_flutter PRIVATE -O3 -ffunction-sections -fdata-sections)
target_link_options(whisper_flutter PRIVATE -Wl,--gc-sections)
target_link_libraries(whisper_flutter PRIVATE whisper ${WHISPER_OPENCL_LIB} ${CMAKE_THREAD_LIBS_INIT})
