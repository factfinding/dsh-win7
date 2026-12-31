# 构建与适配新版本

本文写给要自己构建 Win7 版、或者把适配移植到 DSH 新版本的人。目录约定和常用命令见 [CLAUDE.md](../CLAUDE.md)；每项改动的原因写在对应的提交信息和代码注释里。

所有命令都在仓库根目录下用 PowerShell 7 运行。

## 版本对应（dsh-v0.4.0-rc.2-win7.1）

| 组件 | 版本 | 固定在哪里 |
|---|---|---|
| DSH | 上游 tag `dsh-v0.4.0-rc.2` | 子模块 `deepseek-harness`。fork 分支 `dsh-v0.4.0-rc.2-win7` 上有 16 个提交：9 个 Win7 适配、2 个自动更新（更新地址；遵守 `useMultipleRangeRequest`，否则从 0.3.0 起每次都下整包）、1 个自带 Python 的 PDF 库、3 个电脑操作（在 Win7 上运行；截最大化窗口和对话框；有 .NET 4.8 才默认开）、1 个应用画面预览；tag 是 `dsh-v0.4.0-rc.2-win7.1`（安装包版本号 0.4.0-rc.2）。0.3.0-rc.1 和 rc.2 的适配做完了但没有发布 |
| Electron | 44.2.0：Chromium 152.0.7977.76（`src@0d89dfa2`），electron_node `71b8b174`（v24.20.0）。DSH 0.3.0 声明 `^44.11.5`，社区补丁目前只到 44.2.0，fork 里钉在 44.2.0 | `scripts/electron.gclient`、`scripts/electron-sync.cmd`；gn 参数在 `scripts/electron-release.gn`；版本钉在主仓库 `apps/desktop/package.json` |
| pnpm | 11.28.5（随自带运行时分发） | 主仓库根目录 `package.json` 的 `packageManager` |
| Electron Win7 补丁 | [e3kskoy7wqk/Electron-for-windows-7](https://github.com/e3kskoy7wqk/Electron-for-windows-7) `1086a0a7`（目录 `v44.2.0`），其中 17 个不打，外加 `win7-fixes/electron` | `scripts/apply-electron-win7-patches.ps1`（不打的补丁在 `$skip` 里） |
| 自带 Node | 24.22.3，外加 `win7-fixes/node/v24.22.3` 的 7 个补丁 | 主仓库 `scripts/primary-runtime/lock.json` 里的 `nodeSha256` |
| 自带 Python | PythonVista 3.12.14 NuGet 包 | `lock.json` 里的 `pythonNupkg` |
| 自带 Python 的 PDF 库（只加在 win-x64） | pdfplumber 0.11.10、pdfminer.six 20260107、PyMuPDF 2.1 及其依赖，共 18 个；pypdf 从 0.3.0 起由上游自带（6.21.4）；其中 cryptography 50.0.2、onnxruntime 1.32.0 和 PyMuPDF 2.1 是带兼容层的重打包 | `lock.json` 里 `targets.win-x64` 的 `wheels` 和 `pythonPackages`；带 `win7Shim` 的两项由 `scripts/build-win7-python-wheels.ps1` 生成 |
| PowerShell | 7.2.24 win-x64 zip（sha256 `a1ccb6d8ad52f917470a136c3752af4465f261bcbe570cf44f52aa69ae6e867e`） | `out\pwsh\*.sha256` |
| ripgrep | 15.0.0（`@vscode/ripgrep` 1.18.0 带的版本） | `scripts/build-ripgrep.ps1` |
| winpty | 0.4.3（`winpty-0.4.3-msvc2015.zip`） | `scripts/build-pty-winpty.ps1` |
| 覆盖层固定的 npm 包 | `@vscode/ripgrep` 1.18.0、`sharp` 0.35.5、`@deepseek-ai/libreoffice-kit` 0.2.5（引擎包 `libreoffice-kit-win32-x64` 0.2.4）、`sherpa-onnx-node` 1.13.8 及各自的 win32-x64 包 | `scripts/build-win7-overlay.ps1` 从参考 `node_modules` 读出，写进覆盖层清单的 `pins` |
| VC++ 运行库（用户安装） | 14.44.35211 | README |

## 从零构建

### 准备

- **磁盘和机器：** Electron 的源码和产物要 100 GB 以上；编译时内存越大越好（本机 23 GB，`ELECTRON_JOBS=12`）。
- **工具：**
  - Visual Studio 2022，带 C++ 桌面开发、ClangCL 和 Windows SDK。
  - Rust：rustup stable，加上 `rust-src` 组件。
  - 7-Zip（`C:\Program Files\7-Zip`）。
  - .NET SDK 10：打包时用它编译电脑操作的辅助程序。
  - Python 3：编译 Node 时要用，`python` 要能在 PATH 里找到。Windows 应用商店的 `python` 占位程序不算，排在它后面时会报 "Could not find Python"。
  - 官方 Node 24.22.3：解压到 `tools\node-v24.22.3-win-x64\`，用于主仓库开发和打包。
  - Google 的 depot_tools：clone 到 `depot_tools\`。
- **克隆：** clone 时一律关掉 CRLF 转换，补丁要求 LF：
  ```powershell
  git -c core.autocrlf=false -c core.longpaths=true clone --recurse-submodules https://github.com/factfinding/dsh-win7
  ```
- **主仓库依赖：** 在 `deepseek-harness\` 下照 CLAUDE.md 的"主仓库本机环境"安装。

### 各部分产物（都放在 `out\`）

1. **Node**
   ```powershell
   git -c core.autocrlf=false clone --depth 1 --branch v24.22.3 --config core.autocrlf=false https://github.com/nodejs/node node
   git -C node switch -c win7
   git -C node am ..\win7-fixes\node\v24.22.3\*.patch
   cmd /c scripts\build-node.cmd *> out\build-node.log
   ```
   把 `node\Release\node-v24.22.3-win-x64.zip` 拷到 `out\`。编译结果不是逐字节可复现的，所以要把主仓库 `lock.json` 的 `nodeSha256` 改成自己这个 zip 的值。
2. **Electron**
   - clone 补丁仓库：
     ```powershell
     git -c core.autocrlf=false clone https://github.com/e3kskoy7wqk/Electron-for-windows-7 patches/Electron-for-windows-7
     git -C patches/Electron-for-windows-7 checkout 1086a0a7
     ```
   - 依次运行：
     - `cmd /c scripts\electron-sync.cmd`：拉源码，不带历史。
     - `scripts\apply-electron-win7-patches.ps1`：打补丁。之后不要再 `gclient sync`，否则补丁会被重置。补丁仓库里有 17 个补丁不打，清单和原因在脚本的 `$skip` 里。它们把上游的 SRWLock、条件变量、InitOnce 等 Vista/Win7 API 换回了 XP 时代的写法，这些文件因此保持上游原样。其中 11 个补丁用自己写的锁代替 SRWLock，锁有争用时会调用 `CreateEvent`，把线程的 last error 清成 0。这个锁用在 PartitionAlloc 的 malloc/free 里，libuv 对不存在的目录 opendir 时就会把失败当成成功，导致 Host 崩溃（[issue #4](https://github.com/factfinding/dsh-win7/issues/4)）。
     - `cmd /c scripts\electron-build.cmd`：编译。
   - 把 `e\src\out\Release\dist.zip` 拷成 `out\electron-v44.2.0-win32-x64.zip`。
3. **ripgrep**
   - 在 `ripgrep\` 里 clone BurntSushi/ripgrep 的 tag `15.0.0`，然后运行 `scripts\build-ripgrep.ps1`。
   - 把 `out\ripgrep-target\x86_64-win7-windows-msvc\release-lto\rg.exe` 拷成 `out\rg-15.0.0-win7-x64.exe`。
4. **winpty：** 下载 [winpty 0.4.3](https://github.com/rprichard/winpty/releases/tag/0.4.3) 的 `winpty-0.4.3-msvc2015.zip`（sha256 `35a48ece…`，完整值见 `scripts/build-pty-winpty.ps1`），解压到 `out\winpty\extract\`。
5. **PowerShell：** 下载 [PowerShell 7.2.24](https://github.com/PowerShell/PowerShell/releases/tag/v7.2.24) 的 `PowerShell-7.2.24-win-x64.zip`，放到 `out\pwsh\`。旁边建一个同名 `.sha256` 文件，里面只写哈希值。
6. **参考 node_modules：** 用官方 Node 在 `out\host-web-0.4.0-rc.2\` 里运行 `npm install --ignore-scripts @deepseek-ai/dsh@0.4.0-rc.2`。覆盖层以这些文件为原件，记下它们的 sha256，并读出要固定的版本。
7. **覆盖层：** 运行 `scripts\build-win7-overlay.ps1 -Reference out\host-web-0.4.0-rc.2\node_modules`，生成 `out\win7-runtime-overlay\`。兼容层 DLL 会在这一步编译。
8. **自带 Python 的重打包 wheel：** 运行 `scripts\build-win7-python-wheels.ps1`，生成 `out\win7-python-wheels\`。它从 PyPI 下载 cryptography、onnxruntime 和 PyMuPDF 的原版 wheel，改写其中原生文件的导入表、放进兼容层 DLL（dshw7；按 onnxruntime 的导入生成的 dsho；dshmu），再重新打包，并更新 wheel 里 `RECORD` 记录的哈希。PyMuPDF 不缺函数，缺的是功能：MuPDF 用 `fopen(..., "wb+x")` 新建文件，Win7 的 UCRT（KB2999226，10.0.10240）不认识 `x`，直接以 0xC0000417 结束进程，`Document.save(路径)` 一调用 Python 就退出。静态导入检查发现不了这类问题，这是在虚拟机里实际运行时发现的。
   - 兼容层用 `/Brepro` 编译，同样的源码和工具链会得到逐字节相同的 wheel。打包时 `prepare.ts` 按 `lock.json` 的 sha256 校验，对不上（比如换了 VS 版本）就把 `lock.json` 里带 `win7Shim` 那几项的 sha256 改成 `out\win7-python-wheels\*.whl.sha256` 里的值。
   - 没有设 `DSH_WIN7_PYTHON_WHEELS` 时，准备 primary-runtime 会直接报错，不会用 PyPI 上的原版代替。
9. **打包：**
   - 先建 `deepseek-harness\apps\desktop\.env.windows`：
     ```
     DSH_DESKTOP_APP_ID=local.dsh-win7.harness
     DSH_DESKTOP_AUTO_UPDATE_ENV=production
     DSH_DESKTOP_MANDATORY_UPDATE_PROD_ORIGIN=https://policy.invalid
     DSH_DESKTOP_MANDATORY_UPDATE_CONFIG='{}'
     ```
     这里的地址是强制更新策略用的，指向不存在的 `policy.invalid`，所以不会触发强制更新。普通的自动更新另走 `DSH_WIN7_UPDATE_URL`，见下面的"发布"。
   - 再运行 `scripts\package-desktop-win7.ps1`（加 `--check` 只检查配置）。没设 `DSH_WIN7_UPDATE_URL` 时，它让包从本仓库 Release 的 `releases/latest/download/` 检查更新。
   - 产物在 `deepseek-harness\apps\desktop\.desktop-build\targets\win-x64\unsigned-artifacts\`：安装包、它的 `.blockmap` 和 `stable.yml`。
   - 打包最后的自检（`smoke-packaged-runtime`）偶尔会超时：离线安装插件那一步只给 120 秒，而新生成的程序第一次运行会比较慢。这时安装包其实已经生成，在 `deepseek-harness\apps\desktop\` 下单独重跑 `corepack pnpm exec tsx scripts/smoke-packaged-runtime.ts --unsigned`，通过即可（0.2.1-rc.2 和 rc.3 两次打包都遇到了）。
   - 从 0.3.0 起，打包时安装自带运行时依赖的 npm 源只看 `DSH_DESKTOP_NPM_REGISTRY`（默认 `https://registry.npmjs.org/`），`npm_config_registry` 等变量会被去掉。`prepare:dsh` 报 `ECONNRESET` 或 `ERR_PNPM_META_FETCH_FAIL` 时，多半是网络不稳，换一个源再打包，比如 `$env:DSH_DESKTOP_NPM_REGISTRY = 'https://registry.npmmirror.com/'`。包内容按 lockfile 的完整性哈希校验，换源不影响结果。
   - 构建阶段偶尔会在 inspector 的 DevTools 那一步报 `EPERM: operation not permitted, rename …devtools.build-xxxx -> …devtools`：刚写出的几千个文件被别的进程（多半是杀毒软件扫描）占着。重新打包即可。
   - 打包时开着 VS Code，要在工作区设置的 `files.watcherExclude` 里排除 `**/.desktop-build/**`，改完重启 VS Code 才生效。Python Environments 扩展（`ms-python.vscode-python-envs`）每看到一个 `.py` 变化就启动一个 `rg` 扫描工作区，而打包要解压几千个 `.py`，`rg` 会占满所有 CPU。表现是电脑卡死，或者 `prepare:primary-runtime` 报 `spawnSync …python.exe ETIMEDOUT`（Python 自检每步限 120 秒）。排除后，打包从超时失败变成约 10 分钟完成。

### 检查与测试

- **静态导入检查：** 每次出新包都要跑一遍：
  ```powershell
  scripts\check-win7-rtm-imports.ps1 -Root <win-unpacked 目录>
  ```
  它核对每个 exe/dll/node/pyd 的静态导入，基准是原版 SP1 + KB2533623 + KB4474419 + VC++/UCRT。需要准备：
  - `out\win7-sp1-rtm\install.wim`：从 Win7 SP1 x64 安装镜像的 `sources\` 里取。
  - `out\win7-sp1-rtm\updates\KB4474419\{System32,SysWOW64}\`：从装了 KB4474419 的机器上拷出这个补丁更新过的 DLL。

  目前只允许出现三项：ConPTY 组件（Win7 上不用）、reflink（加载失败后会自动改用复制），以及 0.3.0 新增的应用画面预览辅助程序 `dsh-app-cast-helper.exe`（要 Windows 10；Win7 上不启动它，预览改由电脑操作的辅助程序提供，见"适配 DSH 新版本"的电脑操作部分）。
- **虚拟机测试：**
  - 至少用一台只装了必需更新的全新 Win7 SP1。
  - 分别从开始菜单和从安装程序结束页的"运行"启动 DSH。从结束页启动时，DSH 会继承安装程序所在的 Job：Win7 的程序兼容性助手建的，只允许显式脱离。在这种情况下，命令进程要先脱离它才能加入自己的 Job，见 fork 里 `fix(windows): leave the creator's Job…` 那个提交。
  - 测试脚本：
    - `scripts/win7-smoke.js`：Node 本身；
    - `scripts/win7-native-test.js`：原生模块；
    - `scripts/win7-voice-test.js`：语音推理；
    - `scripts/win7-command-path-test.ps1`：登记和清理 `dsh` 命令用的 PATH 脚本，在 PowerShell 2.0 和自带的 7 上都要跑；
    - `scripts/win7-gpu-check.cmd`：用 DevTools 端口启动 DSH，读出 `chrome://gpu` 的特性状态，判断是否开了 GPU 加速。实体机装 KB2670838 后为开启；虚拟机里 Chromium 的黑名单屏蔽了 VMware 显卡，始终是软件渲染；
    - `scripts/win7-job-probe/`：查进程所在的 Job。

## 适配 DSH 新版本

假设上游新 tag 是 `dsh-vX`，上一次适配的是 `dsh-v0.4.0-rc.2`：

1. **迁移源码改动**
   ```powershell
   git -C deepseek-harness fetch origin --tags
   git -C deepseek-harness switch -c dsh-vX-win7 dsh-vX
   git -C deepseek-harness cherry-pick dsh-v0.4.0-rc.2..dsh-v0.4.0-rc.2-win7
   ```
   - 逐个解决冲突。16 个提交各管一件事，提交信息写了原因，可以据此判断上游是否已经换了做法。
   - 上游会挪目录：0.3.0-rc.2 把电脑操作从 `packages/experimental/` 挪到了 `packages/computer-use/`。改动跟着文件走，cherry-pick 一般能自动跟上；跟不上时按新路径重新打。
   - 冲突解决完以后，先在主仓库里 `corepack pnpm install --frozen-lockfile`，再继续 cherry-pick。否则 pre-commit 钩子可能因为 `node_modules` 还是旧版本而报错（比如 "Provider metadata is stale"）。
   - 如果某个包不再声明某个依赖，pnpm 不会删掉它在这个包 `node_modules\.bin` 里留下的启动脚本。等那个依赖的旧版本被清掉，打包就会报 `Cannot find module …\.pnpm\<包>@<旧版本>\…`（0.2.1-rc.3 时 `apps/desktop` 的 tsx 就是这样）。找出指向不存在的 `.pnpm` 目录的启动脚本，删掉就行。
   - 自动合并的地方也要逐个核对。0.2.1 时上游重构过 Node 下载和打包脚本，Win7 的改动要按新结构重新接入。
2. **对照依赖版本，有变化的部分重做**
   - **Electron：** `apps/desktop/package.json` 不再是 44.2.0 时，要换成 Electron-for-windows-7 对应版本的补丁，重新编译。必要时更新 `win7-fixes/electron` 和 `electron-release.gn`。换补丁版本时还要重新核对 `apply-electron-win7-patches.ps1` 的 `$skip`：
     - 新版本的补丁哈希可能变了，脚本遇到清单里没有的哈希会报错；
     - 新版本可能又在别处加了这种锁，用 `grep -rl ExfAcquirePushLockExclusive <补丁目录>` 查；
     - 跳过的补丁改过的文件，不能再被别的补丁改，否则后面的补丁可能打不上。
   - **Node：** `scripts/primary-runtime/lock.json` 的 Node 版本变了时，在新版本上重新打 `win7-fixes/node` 的补丁，改好后导出到 `win7-fixes/node/<新版本>/`，重新编译并更新 `nodeSha256`。
   - **Python：** 版本变了时，换成 PythonVista 对应版本，更新 `pythonNupkg`。
   - **Python 的 PDF 库：** 上游 `lock.json` 的共用 `pythonPackages` 变了（比如 numpy、Pillow 升级）时，把新的共用版本写成约束文件（每行 `名字==版本`），用自带的 Python 重新解析 win-x64 的 PDF 库，再按报告更新 `targets.win-x64` 的 `wheels` 和 `pythonPackages`。PyMuPDF 2.x 和 cryptography 新版没有 mac-x64 的 wheel，所以 PDF 库只加在 win-x64：
     ```powershell
     <python.exe> -I -m pip install --dry-run --report pdf.json --only-binary=:all: --platform win_amd64 --python-version 3.12 `
       --implementation cp --abi cp312 --target <空目录> -c bundled.txt pdfplumber pdfminer.six pymupdf
     ```
     - cryptography、onnxruntime 或 PyMuPDF 的版本变了时，改 `build-win7-python-wheels.ps1` 里的 URL 和 sha256 再运行。兼容层的转发表按新文件的导入自动生成，但要先对新 wheel 跑 `check-win7-rtm-imports.ps1`，看缺的函数是否还是兼容层实现的那几个。
     - `build-win7-python-wheels.ps1` 只处理这三个包。其他新增或升级的二进制包也要先做静态导入检查，再把 `out\primary-runtime-*` 里的 Python 拷进虚拟机，运行 `scripts/primary-runtime/smoke.py`（它会写、读、解密 PDF）。
   - **pnpm：** 不要升级到 pnpm 12，它的原生程序在 Win7 上启动失败。
   - **原生包：** 按新版本建参考目录 `out\host-web-<版本>`，和覆盖层清单里记录的原件 sha256 逐个比对。都相同时，现有覆盖层可以原样复用（0.2.1 就是这样）；有变化时再用 `-Reference` 指向新目录运行 `build-win7-overlay.ps1`，按新文件重新生成兼容层的导出表，并复查缺哪些函数。打包时也会做同样的 sha256 检查，原件对不上就直接失败，不会悄悄换错文件。
     - 原生文件换了名字或换了构建方式时，覆盖层脚本也要跟着改。0.2.2-rc.3 的 LibreOffice Kit 0.2.3 把引擎从 `libreoffice-kit.exe` 换成了 `dsoffice.exe`，还开始从 Win8 才有的 API Set 名（如 `api-ms-win-core-version-l1-1-0.dll`）导入。先对参考目录里的新文件跑 `check-win7-rtm-imports.ps1`：缺的若只是 API Set 名、函数本身 Win7 有，就把这个名字也改成兼容层，用 `gen-forward-def.ps1 -ForwardTo` 转发到 Win7 上的 DLL，并把那个 DLL 的 `.lib` 加进 `build-shim.cmd`；Win7 真没有的函数在兼容层里实现。
     - 按序号导入（没有函数名）的要特别注意：dsoffice.exe 从 `api-ms-win-shcore-path-l1-1-0.dll` 导入序号 170，Win7 没有这个 DLL，exe 一启动就报 `0xC0000135`。序号对应的函数名查 Windows SDK 的 `OneCore_apiset.Lib`（`dumpbin /headers` 里的 Symbol name 和 Ordinal），再用 `-Ordinals` 让兼容层以同一个序号导出、按名字转发。`check-win7-rtm-imports.ps1` 从这一版起会检查按序号的导入。
     - 导入齐全不等于能跑。换了引擎的原生包要在虚拟机里实际调用一次，比如 Office 转换就用装好的 DSH 当 Node（`ELECTRON_RUN_AS_NODE=1`）调用 LibreOffice Kit 的 `createConverter().render()`，确认结果里 `backend` 是 `native`。
   - **上游新代码：** 搜一下新出现的 `powershell.exe` 调用（Win7 上是 2.0）、无条件调用 `node-addon-require-builtin` 的地方，以及新增的 koffi 绑定和安装程序原生代码。
     - 0.3.0 的卸载程序会先删掉自带的 PowerShell 7，再用系统的 PowerShell 清理 PATH 和注册表，所以 `apps/desktop/scripts/uninstall-registration.ps1` 和它引用的 `command-path.ps1` 必须能在 PowerShell 2.0 上运行。改过这两个文件后，先在 Win7 上跑 `scripts/win7-command-path-test.ps1`，再实际卸载一次：卸载前要在 DSH 里用"应用"菜单的"管理 dsh 命令"登记。DSH 是用 PowerShell 7 登记的，直接用 2.0 调脚本登记，得到的 PATH 可能不一样，会漏掉问题。
     - 从 0.4.0 起，上游的打包脚本（`prepare-dsh.ts`、`prepare-runtime.ts`）在 Windows 上改用工作区的 `electron` 包当 Node，来安装和探测自带的运行时。那个包是官方版，不是要打进安装包的 Win7 版，而且设了 `ELECTRON_SKIP_BINARY_DOWNLOAD` 时根本没有 exe。Win7 分支只在目标架构和本机不同时才用它，其余情况仍用准备好的 Win7 版 Electron。
     - `node-addon-require-builtin` 不认识 Electron 44.2.0。Desktop 带着 `--expose-internals` 运行，大部分内部模块可以直接 `require`；`internal/bootstrap/realm` 不行，要的是 `internalBinding` 时改从 `internal/test/binding` 取。
   - **电脑操作：** 辅助程序 `dsh-cua-windows.exe` 和指针动画 `dsh-cua-animator.exe` 是 .NET Framework 4.8 程序，打包时从源码编译（`packages/computer-use/cua-windows/native/entry`），所以 Win7 的改动直接写在源码里：
     - `Win32.cs` 里 Win8 以后才有的函数（`RoInitialize`、`GetDpiForWindow`、`GetDpiForMonitor`、`SetThreadDpiAwarenessContext`、`GetApplicationUserModelId`）都包了一层，Win7 上走替代写法。上游新加这类调用时要照样包一层，否则辅助程序在 Win7 上一调用就找不到入口点。用到 WinRT 类型的方法要放在 `NoInlining` 的方法里，Win7 上连 JIT 编译都不能碰到它们。
     - 截图在 `LegacyWindowCapture.cs`：先截屏幕，窗口被挡住时用 DWM 的重定向表面（Aero），再不行用 `PrintWindow`，都不行就报 `WINDOW_OBSCURED`，不返回别的窗口的像素。找应用在 `StartMenuCatalog.cs`，读开始菜单快捷方式。
     - Win7 开着 Aero、缩放大于 100% 时，不支持高 DPI 的程序被系统放大显示（DPI 虚拟化），user32 对这类窗口用的是它自己的未缩放坐标，DPI 感知的调用方也一样。所以 `WindowFromPoint`、`ScreenToClient` 在 Win7 上先换算（`WindowFromPhysicalPoint`、`PhysicalToLogicalPoint`），`GetClientRect`、`ClientToScreen` 的结果也换算成屏幕上的实际像素（`LogicalToPhysicalPoint`，只对窗口内的点有效），表面和 `PrintWindow` 截到的图再放大到实际尺寸。
     - 没装 .NET 4.8 时，.NET 的启动器在程序运行之前就弹出英文对话框，问要不要安装，并一直等着；DSH 等辅助程序就绪最多 10 分钟（Windows 的 `connectTimeoutMs`）。开着电脑操作时，DSH 一启动就会拉起辅助程序，所以每次打开 DSH、模型每次重试都会弹。这个对话框就当作给用户的提示，没有关掉它（`COMPLUS_NoGuiFromShim=1` 能关，试过以后决定不用）。对话框关掉后辅助程序退出，模型收到的多半是笼统的 `NATIVE_IO`，所以给模型的 Win7 说明写了：一启动就失败时，多半是缺 .NET 4.8，请提醒用户。辅助程序就绪前退出的错误里也提到 .NET 4.8。
     - **应用画面预览：** 上游用 `dsh-app-cast-helper.exe`（Windows.Graphics.Capture + 跨进程共享 D3D11 纹理）把窗口画面送进 Electron，Win7 上两样都没有。Win7 版改由 `dsh-cua-windows.exe --app-cast` 当预览的配套程序，用上面的截图办法截窗口，以 JPEG 图片的形式发 `frame` 事件（每秒最多 4 张，长边最多 720 像素）。Host 那边的预览收到的媒体是 `{ pictures }`，客户端经 `pictures` 远程流取图画在 canvas 上，代码在 `packages/computer-use/` 的 `app-cast` 和 `cua-windows` 里，判断 Win7 用 `app-cast/src/host/windows7.ts`。`app-cast/src/index.ts` 里上游的每个观看者一个配套程序加 `presentations()` 是按 macOS 的窗口层级写的，条件只看有没有 `cuaCompanionLauncher`，而 Win7 也提供这个启动器，所以那里加了 `!windows7`。上游再改这块时要核对 Win7 是否又走进了 macOS 的分支。
     - **默认开关：** 上游从 0.3.0-rc.3 起默认打开电脑操作（`ui-cua.enabled`）。Win7 版在 `cua/src/default-enabled.ts` 里读注册表的 .NET 4 `Release`，到 528040（4.8）才默认打开，免得没装 .NET 4.8 的用户一打开 DSH 就看到英文的安装对话框；用户在设置里改过的值不受影响。
     - 在虚拟机里至少测：被挡住的记事本和浏览器窗口截图（开、关 Aero 各一次），一个不支持高 DPI 的老程序（比如 Photoshop 7）在 150% 缩放下截图和点击，以及打开"允许请求使用系统鼠标和键盘"后用系统鼠标连画两笔，确认第二笔也落下。
3. **跑上游的测试：** 在主仓库里用 `corepack pnpm exec vitest run --shard=n/3`。在 Windows 本机上要注意：
   - 当前目录的盘符要是大写（`D:\…`），小写时每个文件都报 `Vitest failed to find the runner`。
   - 机器忙时，默认 1 秒的轮询时限会造成假失败，用环境变量 `DSH_COVERAGE_TEST_TIMEOUT_MS=90000` 统一放宽。命令行的 `--testTimeout` 和 `--exclude` 传不到各个测试项目。
   - 从 Git Bash 启动时，把 `C:\Windows\System32` 放到 PATH 前面，否则会用到 GNU tar，它把 `C:` 当成主机名。
   - 换过分支后，上游已删除的包会留下只剩 `lib` 和 `node_modules` 的目录，扫描所有包的测试会因此失败。这些目录 git 没有跟踪，删掉即可。
   - 检查编译产物 `lib` 的测试要在打包之后跑。
4. **出包并验证：** 打包，跑静态导入检查，在虚拟机里测试，方法同上。再按下面的"测试自动更新"，从上一版更新到这一版试一次。
5. **发布**
   - 在 fork 上打 `dsh-vX-win7.1` 并推送分支和 tag。
   - 在本仓库里更新子模块指针、README 和本文的版本表，提交后打同名 tag。
   - 整理 Release 文件，再新建 Release（`X` 是不带 `dsh-v` 的版本号）：
     ```powershell
     scripts\prepare-win7-release.ps1 -Version X     # 输出到 out\release\dsh-vX-win7.1\
     ```
     上传其中的安装包、`.blockmap`、`stable.yml`、`develop.yml` 和 `nightly.yml` 五个文件，`.sha256` 里的值写进 Release 说明。Release 要标为 Latest，不能标成预发布。先用 `gh release create --draft` 建草稿，用 `gh release upload --clobber` 逐个上传（断线就重试），五个文件都齐了再 `gh release edit --draft=false --latest`。否则传到一半断线时，Latest 已经指向缺文件的 Release，已安装的版本检查更新会失败。

## 自动更新

从 0.2.1-rc.5 起，Win7 版用 DSH 自带的更新功能（electron-updater），只改打包配置，不改更新代码：

- 打包时设了 `DSH_WIN7_UPDATE_URL`，未签名的 Windows 包里就会有 `resources\app-update.yml`，DSH 的更新功能看到它才会开启。地址默认是本仓库的 `releases/latest/download/`，GitHub 会把它跳转到标为 Latest 的那个 Release。
- 从 0.3.0 起默认更新频道是 `stable`，找的是 `stable.yml`；设置里还可以选 `develop`，解锁后可以选 `nightly`，分别找 `develop.yml` 和 `nightly.yml`。0.2.2 及更早的版本默认是 `nightly`。Win7 版只有一条发布线，`prepare-win7-release.ps1` 写出的三个文件内容相同。它把里面安装包的地址改成带 tag 的绝对地址 `releases/download/<tag>/<安装包>`，安装包和 `.blockmap` 则按上面的文件名放在同一个 Release 里。
- **增量下载：** 旧安装包取自安装时缓存的 `%LOCALAPPDATA%\@deepseek-aidsh-desktop-updater\installer.exe`。旧版本的 blockmap 优先用同一目录里的 `current.blockmap`，它是上次自动更新时存下的；没有这个文件时（手动安装的版本），electron-updater 把新安装包地址里的新版本号全部换成已安装的版本号，再加上 `.blockmap`，就得到旧版本 blockmap 的地址。按 `dsh-v<版本>-win7.1` 的 tag 和 `deepseek-harness-<版本>-win7-x64-unsigned.exe` 的文件名，这个地址正好落在旧版本自己的 Release 里，所以每个 Release 只放自己的文件。
- 缺 blockmap 或缓存时会退回完整下载。自动更新过以后又手动装了别的版本时，`current.blockmap` 和 `installer.exe` 就对不上了，拼出来的文件过不了 SHA-512 校验，也会退回完整下载。这些情况只是多下载一些，不会装坏。增量的大小取决于两版安装包有多少块相同：rc.3 到 rc.5 要下 31 MB，上游改动大的 0.2.1-rc.5 到 0.2.2-rc.1 要下 398 MB，接近整包。
- GitHub 支持单段 Range 请求，多段的会回 501，所以更新地址带 `useMultipleRangeRequest: false`，一次请求一段。
- 更新是静默安装：DSH 退出，装完后自动重新打开，期间没有窗口。

发布时注意：

- 以后每个 Release 都要带 `stable.yml`、`develop.yml` 和 `nightly.yml` 并标为 Latest，否则 `latest/download/` 下的频道文件会 404，已安装的版本检查不到更新。给旧版本补发的 Release 不要标 Latest（`gh release create --latest=false`）。
- DSH 只认更高的版本号。同一个上游版本重新发布（`win7.2`）时，要用 `--build-version` 抬高版本号，比如 `0.2.1-rc.5` 用 `0.2.1-rc.5.2`；这时 `prepare-win7-release.ps1` 用 `-Version 0.2.1-rc.5.2 -Tag dsh-v0.2.1-rc.5-win7.2`。上游正式版（不带 `-rc`）后面不能这样加，遇到时再定办法。版本号替换后的 blockmap 地址不再落在旧 Release 里，要把旧版本的 blockmap 按算出来的目录和文件名一起上传，否则只是退回完整下载。

### 测试自动更新

在虚拟机里装上一版，让它从本机的测试服务器更新到新版。`scripts/win7-update-test-server.mjs` 模拟 GitHub 的两次跳转、单段 Range 和对多段 Range 的 501，并记下每个请求：

1. 准备服务器目录，`<主机 IP>` 是虚拟机能访问到的本机地址：
   ```powershell
   scripts\prepare-win7-release.ps1 -Version X -BaseUrl http://<主机 IP>:8817/releases/download/ -Out out\update-test\dsh-vX-win7.1
   ```
   再把上一版的 `.blockmap` 放进 `out\update-test\<上一版的 tag>\`，文件名和它在 Release 里的一样：
   ```powershell
   gh release download <上一版的 tag> --repo factfinding/dsh-win7 -p '*.blockmap' -D out\update-test\<上一版的 tag>
   ```
2. 启动服务器：`tools\node-v24.22.3-win-x64\node.exe scripts\win7-update-test-server.mjs out\update-test dsh-vX-win7.1 <主机 IP> 8817`。
3. 在虚拟机里把上一版安装目录下 `resources\app-update.yml` 的 `url` 改成 `http://<主机 IP>:8817/releases/latest/download/`。0.2.1-rc.3 及更早的版本没有这个文件，新建一个：
   ```yaml
   provider: generic
   url: http://<主机 IP>:8817/releases/latest/download/
   channel: nightly
   useMultipleRangeRequest: false
   updaterCacheDirName: '@deepseek-aidsh-desktop-updater'
   ```
   如果这台虚拟机之前自动更新过，再装回旧版来测，先删掉 `%LOCALAPPDATA%\@deepseek-aidsh-desktop-updater\` 下的 `pending` 目录和 `current.blockmap`。不删的话，electron-updater 会直接用 `pending` 里已经下好的安装包；`current.blockmap` 和重装的旧安装包对不上，也会退回完整下载。
4. 在 DSH 里检查更新、下载、安装。服务器日志里安装包的请求应该都是 206，加起来远小于安装包大小，这说明走的是增量下载。装完后 DSH 会自动重新打开，版本变成新版。DSH 不把更新日志写进文件，用 GitHub 实测时没有服务器日志可看，可以在虚拟机里对比 `netstat -e` 的接收字节数。这个计数器不能直接用：VMware NAT 网卡上，下载 100 MiB 它涨了约 3.13 倍，要先除掉，最好先下载一个已知大小的文件校准。想看 electron-updater 的详细日志，就从命令行启动 DSH，它会打印到控制台，增量失败时有 `Cannot download differentially, fallback to full download`。

想测"已安装的这一版再往后更新"时，用 `scripts\package-desktop-win7.ps1 --build-version X.<日期>.<n>` 打一个版本号更高、其余相同的测试包，它的 tag 和文件名按这个版本号来。发布后，还要把 `app-update.yml` 的地址换回 GitHub，从真实的 Release 再测一次。

## 版本号规则

- **fork 分支：** `<上游 tag>-win7`。
- **发布 tag：** `<上游 tag>-win7.<n>`，fork 和本仓库用同一个名字。同一个上游版本修了问题再发布时，`n` 加 1，版本号的处理见上面的"自动更新"。
- **Release 文件名：** `deepseek-harness-<版本>-win7-x64-unsigned.exe` 和同名的 `.blockmap`，再加 `stable.yml`、`develop.yml`、`nightly.yml`。增量下载靠 tag 和文件名里的版本号找到旧版本的 blockmap，不要改这个格式。
- **本仓库 main：** 跟最新的适配。旧版本需要修补时，从它的 tag 开一个 `release/<上游 tag>` 分支。
