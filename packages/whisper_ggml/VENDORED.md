# Vendored whisper_ggml 2.14.1

Copy of [whisper_ggml](https://pub.dev/packages/whisper_ggml) 2.14.1 (MIT),
trimmed to Android and Linux, with these changes:

- **OpenCL GPU backend (Android arm64):** ggml-opencl sources from
  whisper.cpp v1.9.5 (`ggml/src/ggml-opencl`, MIT), kernels embedded at build
  time, Adreno-optimized matmul kernels enabled. Built in
  `android/src/whisper/CMakeLists.txt`.
- **OpenCL headers:** Khronos `OpenCL-Headers` (Apache-2.0) in
  `android/src/whisper/opencl/include`.
- **Link stub:** `opencl/opencl_stub.c` is compiled into a stub
  `libOpenCL.so` only for linking; the app excludes it from the APK so the
  device's vendor driver (`/vendor/lib64/libOpenCL.so`) is used at runtime.
- **GPU switch:** `main.cpp` sets `use_gpu` from the environment variable
  `WHISPER_GGML_USE_GPU=1` (set by the app before loading a model).
- **Fix:** OpenCL buffer-type queries (`get_alignment`, `get_max_size`,
  `get_alloc_size`) lazily initialize the backend context; whisper.cpp
  queries them while loading the model, before a backend exists, which
  crashed with a null-pointer dereference on Adreno.
- **arm64 CPU flags:** `-march=armv8.2-a+dotprod+fp16+i8mm` (Snapdragon 8
  Gen 1 and newer); the upstream baseline armv8-a build is much slower.
