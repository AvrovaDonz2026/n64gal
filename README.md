# N64GAL

N64GAL 是一个面向 Galgame / VN 的 C89 引擎原型。

当前主线重点：

1. 库优先：核心能力通过 `vn_runtime.h` 暴露，`vn_player` 只是可选 CLI 包装。
2. 单一渲染契约：Frontend 输出统一 `VNRenderOp[]`，后端按 ISA 执行。
3. 跨架构主线：`x64/avx2`、`arm64/neon`；`riscv64/rvv` 仅维护 cross/QEMU correctness。
4. 可验证：runtime / preview / pack / save / toolchain 都有测试和 validator。

当前公开稳定版本是 `v1.1.0`，真实内容渲染切片已经进入正式发布范围。

## 版本状态

- 当前对外版本状态：`v1.1.0` 已发布
- 当前正式发布对象：`https://github.com/AvrovaDonz2026/n64gal/releases/tag/v1.1.0`
- 当前 `v1.0.0` 范围决策：先不包含 RVV / riscv64 native 承诺
- 当前最新稳定版本：`v1.1.0`
- `v1.1.0` 范围：自定义场景、真实图片渲染、preview 截图和兼容追加的 session 状态

## 当前范围

当前仓库已经稳定落地并有回归覆盖的主路径：

1. `vn_runtime_run(...)`
2. Session API：`create/step/is_done/set_choice/inject_input/destroy`
3. Runtime build-info / snapshot / file save-load API
4. `vn_previewd` / `vn_preview_run_cli(...)`
5. `vnsave` 的 `probe` / `migrate`
6. `tools/toolchain.py validate-all`

Session API：`create/step/is_done/set_choice/inject_input/destroy`。

Runtime 当前也已公开 `VN_RUNTIME_PERF_DYNAMIC_RESOLUTION`，但默认仍保持 `off`。
当前最小公开 save/load 范围固定为 `runtime-session-only`，不等同于通用宿主 save ABI。
Legacy 包的场景名仍固定为 `S0/S1/S2/S3/S10`；带 `VNSC` catalog 的内容包接受项目声明的合法 ASCII 场景名。

`v1.1.0` 在保留这条 legacy 基准路径的同时加入内容项目场景目录、背景和持久立绘层。版本边界继续固定为 Runtime API v1、Preview Protocol v1、`vnpak v2` 和 `vnsave v1`；真实内容能力不通过升级这些公开主版本实现。

首个 `v1.0.0` 当前只承诺：

1. `x64 Linux`
2. `x64 Windows`
3. `arm64 Linux`
4. `arm64 Windows`
5. `scalar`
6. `avx2`
7. `neon`

不纳入首个 `v1.0.0` 默认承诺：

1. `riscv64 native / RVV` 发布级支持
2. `avx2_asm` 默认优先级
3. `JIT`
4. `SSE2` / `x64 no-AVX2` 优化路径

首个 `v1.0.0` 正式版当前只承诺前四项；`riscv64 + Linux` 继续保留在长期路线图中，但按 `post-1.0` 处理。

详细发布边界见 [docs/release-roadmap-1.0.0.md](./docs/release-roadmap-1.0.0.md) 和 [docs/compat-matrix.md](./docs/compat-matrix.md)。
更多发布背景见 [docs/release-v1.0.0.md](./docs/release-v1.0.0.md)、[docs/release-evidence-v1.0.0.md](./docs/release-evidence-v1.0.0.md)、[docs/release-package-v1.0.0.md](./docs/release-package-v1.0.0.md)、[docs/release-checklist-v1.0.0.md](./docs/release-checklist-v1.0.0.md) 和 [docs/release-triage-v1.0.0.md](./docs/release-triage-v1.0.0.md)。

`v1.1.0` 的发布范围与最终证据见 [roadmap](./docs/release-roadmap-1.1.0.md)、[release note](./docs/release-v1.1.0.md)、[evidence](./docs/release-evidence-v1.1.0.md)、[package](./docs/release-package-v1.1.0.md) 和 [checklist](./docs/release-checklist-v1.1.0.md)。RVV native 因没有设备证据继续延期，不进入本版本正式性能承诺。

## 代码优先

如果 README、文档与实现冲突，请优先看：

1. `include/*.h`
2. `examples/host-embed/*`
3. `tests/unit/test_runtime_api.c`
4. `tests/unit/test_runtime_session.c`
5. `tests/integration/test_preview_protocol.c`
6. `tools/toolchain.py`

## 仓库结构

```text
include/        对外头文件
src/core/       runtime / renderer / vm / save / pack
src/frontend/   Frontend -> RenderOp
src/backend/    scalar / avx2 / neon / rvv
src/tools/      preview 等无 GUI 工具入口
tools/          scriptc / packer / migrate / probe / validate / toolchain
tests/          unit / integration / perf
examples/       宿主嵌入示例
templates/      最小内容模板与宿主模板
docs/           API / perf / release / migration / governance
```

当前实现层也已按职责拆开：

1. Runtime：`runtime_input.c + runtime_parse.c + runtime_cli.c + runtime_session_support.c + runtime_session_loop.c + runtime_persist.c`
2. Preview：`preview_parse.c + preview_cli.c + preview_report.c`

## 快速开始

### 1. 生成 demo 资源

```bash
./tools/scriptc/build_demo_scripts.sh
./tools/packer/make_demo_pack.sh
```

输出默认写到：

1. `assets/demo/demo.vnpak`
2. `assets/demo/manifest.json`
3. `assets/demo/content-demo.vnpak`

### 2. 构建

推荐：

```bash
cmake -S . -B build -DVN_BUILD_PLAYER=ON
cmake --build build
```

直接用 `cc` 也可以：

```bash
cc -std=c89 -pedantic-errors -Wall -Wextra -Werror -Iinclude \
  src/main.c \
  src/core/error.c \
  src/core/backend_registry.c \
  src/core/renderer.c \
  src/core/save.c \
  src/core/vm.c \
  src/core/pack.c \
  src/core/platform.c \
  src/core/runtime_cli.c \
  src/core/runtime_input.c \
  src/core/runtime_parse.c \
  src/core/runtime_persist.c \
  src/core/runtime_session_support.c \
  src/core/runtime_session_loop.c \
  src/core/scene_catalog.c \
  src/core/runtime_texture.c \
  src/core/dynamic_resolution.c \
  src/frontend/render_ops.c \
  src/frontend/dirty_tiles.c \
  src/backend/common/pixel_pipeline.c \
  src/backend/avx2/avx2_backend.c \
  src/backend/avx2/avx2_fill_fade.c \
  src/backend/avx2/avx2_textured.c \
  src/backend/neon/neon_backend.c \
  src/backend/rvv/rvv_backend.c \
  src/backend/scalar/scalar_backend.c \
  -o /tmp/vn_player
```

### 3. 运行

```bash
/tmp/vn_player --scene=S0 --backend=scalar --resolution=600x800 --frames=120 --dt-ms=16
```

常用参数：

1. `--scene=<catalog 场景名>`；legacy 包使用 `S0|S1|S2|S3|S10`
2. `--backend=auto|scalar|avx2|avx2_asm|neon|rvv`
3. `--resolution=600x800`
4. `--frames=<N>`
5. `--dt-ms=<N>`
6. `--trace`
7. `--keyboard`
8. `--quiet`
9. `--load-save=<save.vnsave>`
10. `--save-out=<save.vnsave>`
11. `--save-slot=<N>`
12. `--save-timestamp=<N>`

### 4. macOS 与 Android

macOS 使用原生 C89 构建；CI 在 Apple Silicon（`macos-15`）和 Intel（`macos-15-intel`）上执行渲染 smoke。arm64 断言实际后端为 `neon`；Intel 先读 `sysctl -n hw.optional.avx2_0`，只有系统明确暴露 AVX2 时才要求 `avx2`，被虚拟化屏蔽时只接受精确的 `scalar` 回退。

Android 是库优先接入，不附带 JNI、Activity、Surface 或 APK：

```bash
export ANDROID_NDK_HOME=/path/to/ndk/29.0.14206865
ANDROID_ABI=arm64-v8a BUILD_DIR=build_android_arm64 ./scripts/ci/run_android_ndk_build.sh
ANDROID_ABI=x86_64 BUILD_DIR=build_android_x86_64 ./scripts/ci/run_android_ndk_build.sh
```

在宿主 app 的 CMake 中 `add_subdirectory(path/to/n64gal)` 并链接 `vn_core`；Android 构建会为该静态归档打开 PIC，便于并入 app 自己的 `.so`。宿主通过真实且当前进程可读的 pack 路径调用 `vn_runtime_*`，并自行负责画面呈现、保存目录与生命周期。CI 在 x86_64 emulator 上执行 `test_runtime_api`、`test_resource_texture_backend`（真实内容 CRC 由测试自身固定）与平台身份测试，不强制模拟器暴露 AVX2；arm64-v8a 只提供 NDK 构建/ELF 证据。该矩阵只表示构建与运行 smoke，不改变 `docs/compat-matrix.md` 的正式平台承诺。

## Preview

`vn_previewd` 用于 editor / CI / 脚本驱动的结构化预览。

```bash
./build/vn_previewd \
  --project-dir=. \
  --scene=S2 \
  --resolution=600x800 \
  --frames=8 \
  --trace \
  --command=set_choice:1 \
  --command=inject_input:choice:1 \
  --command=step_frame:8
```

协议说明见 [docs/preview-protocol.md](./docs/preview-protocol.md)。

## Runtime API

一次性运行：

```c
#include "vn_runtime.h"

int run_once(void) {
    VNRunConfig cfg;
    VNRunResult res;

    vn_run_config_init(&cfg);
    cfg.scene_name = "S2";
    cfg.frames = 120u;
    cfg.emit_logs = 0u;
    return vn_runtime_run(&cfg, &res);
}
```

Session 模式：

```c
#include "vn_runtime.h"

int run_session(void) {
    VNRunConfig cfg;
    VNRuntimeSession* s;
    VNRunResult res;
    int rc;

    vn_run_config_init(&cfg);
    cfg.emit_logs = 0u;

    rc = vn_runtime_session_create(&cfg, &s);
    if (rc != 0) {
        return rc;
    }

    while (vn_runtime_session_is_done(s) == 0) {
        rc = vn_runtime_session_step(s, &res);
        if (rc != 0) {
            break;
        }
    }

    (void)vn_runtime_session_destroy(s);
    return rc;
}
```

`vn_runtime.h` 当前还提供：

1. `vn_runtime_query_build_info(...)`
2. `capture_snapshot/create_from_snapshot`
3. `save_to_file/load_from_file`

这些 API 当前已按 `public stable v1` 对外承诺，正式 persistence 边界见 [docs/api/runtime.md](./docs/api/runtime.md)。

## Save / Probe / Migrate

推荐统一从 toolchain 入口走：

```bash
python3 tools/toolchain.py migrate-vnsave --in tests/fixtures/vnsave/v0/sample.vnsave --out /tmp/sample.v1.vnsave
python3 tools/toolchain.py probe-vnsave --in tests/fixtures/vnsave/v1/sample.vnsave
python3 tools/toolchain.py validate-all
python3 tools/toolchain.py validate-release-audit --allow-dirty
```

如果已经用 CMake 构建，也可以直接运行：

```bash
./build/vnsave_migrate --in tests/fixtures/vnsave/v0/sample.vnsave --out /tmp/sample.v1.vnsave
./build/vnsave_probe --in tests/fixtures/vnsave/v1/sample.vnsave
```

## 模板

当前模板入口：

1. `templates/minimal-vn/`
2. `templates/host-embed/`
3. [docs/project-layout.md](./docs/project-layout.md)

## 质量门禁

最常用的本地门禁：

```bash
./scripts/check_c89.sh
bash scripts/check_api_docs_sync.sh
python3 tools/toolchain.py validate-all
ctest --test-dir build --output-on-failure
```

如果要直接走 toolchain / probe 入口，最小示例：

```bash
python3 tools/toolchain.py validate-host-sdk-contracts
python3 tools/toolchain.py probe-preview --scene=S2 --frames=2 --command=step_frame:2
python3 tools/toolchain.py probe-perf-summary tests/fixtures/perf_summary/sample_perf_summary.csv
python3 tools/toolchain.py probe-perf-compare tests/fixtures/perf_compare/sample_perf_compare.csv
python3 tools/toolchain.py probe-kernel-bench tests/fixtures/kernel_bench/sample_kernel_bench.csv
python3 tools/toolchain.py probe-kernel-compare tests/fixtures/kernel_compare/sample_kernel_compare.csv
```

另外，本地 correctness 套件现在也会额外做一条 optimized perf build smoke，用来提前发现 `-O2 -DNDEBUG -Werror` 下的 native perf 构建回归。

perf 工具：

```bash
./tests/perf/run_perf.sh --backend scalar --scenes S0,S1,S2,S3,S10 --duration-sec 120 --warmup-sec 20 --dt-ms 16 --resolution 600x800
./tests/perf/run_perf_compare.sh --baseline scalar --candidate avx2 --scenes S1,S3,S10 --duration-sec 2 --warmup-sec 1 --dt-ms 16 --resolution 600x800 --out-dir /tmp/n64gal_perf_smoke
```

## 进一步阅读

1. API 索引： [`docs/api/README.md`](./docs/api/README.md)
2. Runtime： [docs/api/runtime.md](./docs/api/runtime.md)
3. Backend： [docs/api/backend.md](./docs/api/backend.md)
4. Pack： [docs/api/pack.md](./docs/api/pack.md)
5. Save： [docs/api/save.md](./docs/api/save.md)
6. Save 版本策略： [docs/vnsave-version-policy.md](./docs/vnsave-version-policy.md)
7. Perf： [docs/perf-report.md](./docs/perf-report.md)
8. Release： [docs/release-roadmap-1.1.0.md](./docs/release-roadmap-1.1.0.md)
9. Backend 移植： [docs/backend-porting.md](./docs/backend-porting.md)
10. 兼容矩阵： [`docs/platform-matrix.md`](./docs/platform-matrix.md) / [docs/compat-matrix.md](./docs/compat-matrix.md)
11. 生态扩展： [docs/extension-manifest.md](./docs/extension-manifest.md)
12. 生态治理： [docs/ecosystem-governance.md](./docs/ecosystem-governance.md)
13. 错误与日志： [docs/errors.md](./docs/errors.md)
14. 宿主接入： [docs/host-sdk.md](./docs/host-sdk.md)
15. 项目跟踪： [issue.md](./issue.md)

如需看当前 `1.1.0` 开发与发布框架，直接读：

1. [docs/release-roadmap-1.1.0.md](./docs/release-roadmap-1.1.0.md)
2. [docs/release-v1.1.0.md](./docs/release-v1.1.0.md)
3. [docs/release-evidence-v1.1.0.md](./docs/release-evidence-v1.1.0.md)
4. [docs/release-package-v1.1.0.md](./docs/release-package-v1.1.0.md)
5. [docs/release-checklist-v1.1.0.md](./docs/release-checklist-v1.1.0.md)

历史 `v1.0.0` 收口细节：

1. [docs/release-v1.0.0.md](./docs/release-v1.0.0.md)
2. [docs/release-evidence-v1.0.0.md](./docs/release-evidence-v1.0.0.md)
3. [docs/release-package-v1.0.0.md](./docs/release-package-v1.0.0.md)
4. [docs/release-checklist-v1.0.0.md](./docs/release-checklist-v1.0.0.md)
5. [docs/release-triage-v1.0.0.md](./docs/release-triage-v1.0.0.md)

`README` 只保留入口信息；里程碑、候选路线、长篇进度和细粒度 backlog 统一留在 [issue.md](./issue.md)。
