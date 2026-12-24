@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "PATH=%SystemRoot%\System32;%SystemRoot%\System32\wbem;%SystemRoot%"
set "NoDefaultCurrentDirectoryInExePath=1"
set "dir=%~dp0packages\unverified"
if /i "%~1"=="--check" if not "%~2"=="" set "dir=%~f2"
pushd "%~dp0" || exit /b 2
setlocal EnableDelayedExpansion
set "rc=0"
if /i "%~1"=="--check" goto doCheck
if not "%~1"=="" if /i not "%~1"=="--status" if /i not "%~1"=="--install-required" goto usage

rem ---- English defaults ----
set "title=DSH-Win7 / Download and optional install - no automatic reboot"
set "normal=Standard"
set "admin=Admin"
set "other=Off-target / download only"
set "heading=No. Package               Local       System evidence"
set "present=Present "
set "missing=Missing "
set "partial=Partial "
set "hint=No record does not prove absence. Files are not auto-verified."
set "actions=8 Required files   9 All files   A Download+install   7 Verify   0 Exit"
set "folder=Folder"
set "attempt=Attempt"
set "saved=Downloaded - not verified"
set "exists=Already present - not verified"
set "failed=Failed. Check write access, security policy, network and TLS."
set "batch=Progress"
set "summary=Files present (not verified)"
set "item1=KB2533623 x64"
set "item2=KB4474419 v3"
set "item3=VC++ 14.44 x64"
set "item4=KB2999226 fallback"
set "item5=KB2670838 GPU"
set "item6=.NET 4.8 optional"
set "unknown=Unknown"
set "absent=No record found"
set "skip=Off-target, KB not checked"
set "revision=revision unknown"
set "certFallback=BITS failed. Trying built-in CertUtil HTTPS fallback."
set "certFailed=BITS and CertUtil failed, or the fallback file hash did not match."
set "fallbackHash=CertUtil reported an error, but pinned SHA-256 matches."
set "oldnet=Below 4.8"
set "installed=Installed, version unknown"
set "writeError=Folder not writable. Copy packages.cmd to a writable local folder."
set "installKey=Install"
set "installIntro=Install required components in order. Confirm each one with Y/N. No automatic reboot."
set "installPrompt=Install now? Y=yes N=no"
set "needAdmin=Install needs an elevated (Run as administrator) prompt. Downloading still works."
set "wrongOsInstall=Install is allowed only on Windows 7 SP1 x64. This host is off-target."
set "launching=Launching installer (no automatic reboot)"
set "installOk=Installer returned success"
set "rebootNeeded=Installer returned 3010: reboot required."
set "rebootContinue=Reboot is recommended. Continue anyway? Y=continue N=stop and reboot"
set "installFail=Install failed. Stop, fix it, then rerun the wizard."
set "apiSatisfied=KB2533623 is not applicable, but AddDllDirectory/SetDefaultDllDirectories/RemoveDllDirectory are present; requirement satisfied by later updates."
set "apiMissing=KB2533623 is not applicable and the required loader APIs were not found."
set "wizardDone=Wizard finished. Restart Windows if a reboot is pending before using DSH."
set "skipUcrt=UCRT already present; skipping KB2999226."
set "offerUcrt=UCRT was not found after the VC++ runtime install."
set "certWarn=Local files are not auto hash-verified. Press 7 first if you want that."
set "optionalAsk=Optional component - install on this machine? Y=yes N=skip"
set "pendingReboot=A reboot is pending. Restart Windows, then rerun this wizard."
set "pendingList=Pending reboot evidence:"
set "pendingContinue=Pending reboot detected. Continuing is not recommended. Continue anyway? Y=continue N=stop and reboot"

chcp | findstr.exe /r "936$" >nul && call :chinese
call :detect
if /i "%~1"=="--install-required" goto autoRequired
set "interactive="
if /i not "%~1"=="--status" mode.com con >nul 2>&1 && set "interactive=1"

:menu
if defined interactive color 0B
echo(
echo !title!
echo !os! !sp! [!build! / !arch!]
echo !priv! / !target!
echo Source: !sources!
echo --------------------------------------------------------
echo !heading!
for /l %%N in (1,1,6) do (
  call :package %%N status
  set "label=!item%%N!                        "
  echo %%N  !label:~0,22! !local!    !sys%%N!
)
echo --------------------------------------------------------
echo !hint!
echo !folder!: !dir!
if /i "%~1"=="--status" goto done
echo !actions!
choice.exe /c 1234567890A /n /m "[1-9,0,A] "
set "key=!errorlevel!"
if !key!==12 goto doInstall
if !key!==10 set "rc=0"
if !key! geq 10 goto done
if !key! leq 0 goto done
if !key!==9 call :bundle 6
if !key!==8 call :bundle 3
if !key!==7 call :all
if !key! leq 6 call :package !key! download
goto menu

:bundle
set /a ready=0
for /l %%N in (1,1,%1) do (
  echo [%%N/%1] !batch! - !item%%N!
  call :package %%N download
  if not errorlevel 1 set /a ready+=1 >nul
)
echo !summary!: !ready!/%1
exit /b 0

:usage
echo Usage: packages.cmd [--status ^| --check directory ^| --install-required]
set "rc=2"
goto done

:doCheck
call :all
goto done

:done
if defined interactive color
popd
exit /b !rc!

:all
set "rc=0"
for /l %%N in (1,1,6) do (
  call :package %%N check
  if errorlevel 1 set "rc=1"
)
exit /b !rc!

rem ================= download / status / verify =================
:package
if %1==1 call :spec kb2533623 Windows6.1-KB2533623-x64.msu 58b8b00113fa8b9657d8da5b14bae93f765f29651c81055e3d127d4a22e5c0d6
if %1==2 call :spec kb4474419 windows6.1-kb4474419-v3-x64_b5614c6cea5cb4e198717789633dca16308ef79c.msu 99312df792b376f02e25607d2eb3355725c47d124d8da253193195515fe90213
if %1==3 call :spec vc14 vc_redist.x64.exe cc0ff0eb1dc3f5188ae6300faef32bf5beeba4bdd6e8e445a9184072096b713b
if %1==4 call :spec kb2999226 Windows6.1-KB2999226-x64.msu 43234d2986ca9b0de75d5183977964d161a8395c3396279ddfc9b20698e5bc34
if %1==5 call :spec kb2670838 Windows6.1-KB2670838-x64.msu 9fe71e7dcd2280ce323880b075ade6e56c49b68fc702a9b4c0a635f0f1fb9db8
if %1==6 call :spec net48 NDP48-x86-x64-AllOS-ENU.exe 0a3a390c47e639d0f7fc65b21195fee6b7f65b066f80f70c60fab191d14b7e40

if "%2"=="status" goto stStatus
if "%2"=="check" goto stCheck
goto stDownload

:stStatus
set "local=!missing!"
if exist "!dir!\!file!.part" set "local=!partial!"
if exist "!dir!\!file!" set "local=!present!"
exit /b 0

:stCheck
if exist "!dir!\!file!" goto verifyFile
echo [MISSING] !file!
exit /b 1

:stDownload
if exist "!dir!\!file!" (
  echo [!exists!] !file!
  exit /b 0
)
call :resolveUrl
if not defined url (
  echo [NO SOURCE] !id!
  exit /b 1
)
echo !url!
if not exist "!dir!\" mkdir "!dir!"
if not exist "!dir!\" (
  echo [WRITE] !writeError!
  echo !dir!
  exit /b 1
)
if exist "!dir!\!file!.part" (
  echo [BLOCKED] A .part file already exists: !file!.part
  exit /b 1
)
set "transferRC=0"
for /l %%T in (1,1,3) do (
  echo !attempt! %%T/3 - !file!
  bitsadmin.exe /transfer DSH-!id!-!random! /download /priority foreground "!url!" "!dir!\!file!.part"
  set "transferRC=!errorlevel!"
  if "!transferRC!"=="0" if exist "!dir!\!file!.part" goto downloaded
  echo [BITS] exit=!transferRC!
  if exist "!dir!\!file!.part" goto dlFailed
  if %%T lss 3 ping.exe -n 3 127.0.0.1 >nul
)
echo !certFallback!
call :certutilDownload
if "!errorlevel!"=="0" if exist "!dir!\!file!.part" goto downloaded
goto dlFailed

:downloaded
ren "!dir!\!file!.part" "!file!"
if errorlevel 1 goto dlFailed
echo [!saved!] !file!
exit /b 0

:dlFailed
echo !certFailed!
sc.exe query BITS
echo [!failed!] !file!
exit /b 1

:spec
set "id=%1"
set "file=%2"
set "expected=%3"
exit /b 0

:resolveUrl
set "url="
if exist mirrors.json (
  for /f "tokens=1,2 delims=, " %%A in ('findstr.exe /r /x /c:"  .[a-z0-9-]*.: .https://[a-zA-Z0-9./_-]*.,*" mirrors.json') do (
    if %%A=="!id!": set "url=%%~B"
  )
)
if not defined url call :builtinUrl
exit /b 0

:builtinUrl
if "!id!"=="kb2533623" set "url=https://archive.org/download/windows-6.1-kb-2533623-x-64/Windows6.1-KB2533623-x64.msu"
if "!id!"=="kb4474419" set "url=https://catalog.s.download.windowsupdate.com/c/msdownload/update/software/secu/2019/09/windows6.1-kb4474419-v3-x64_b5614c6cea5cb4e198717789633dca16308ef79c.msu"
if "!id!"=="vc14" set "url=https://download.visualstudio.microsoft.com/download/pr/ced55bd0-7b56-4221-832d-ba87f2f40e8c/CC0FF0EB1DC3F5188AE6300FAEF32BF5BEEBA4BDD6E8E445A9184072096B713B/VC_redist.x64.exe"
if "!id!"=="kb2999226" set "url=https://download.microsoft.com/download/1/1/5/11565a9a-ea09-4f0a-a57e-520d5d138140/Windows6.1-KB2999226-x64.msu"
if "!id!"=="kb2670838" set "url=https://download.microsoft.com/download/1/4/9/14936fe9-4d16-4019-a093-5e00182609eb/Windows6.1-KB2670838-x64.msu"
if "!id!"=="net48" set "url=https://download.microsoft.com/download/f/3/a/f3a6af84-da23-40a5-8d1c-49cc10c8e76f/NDP48-x86-x64-AllOS-ENU.exe"
exit /b 0


:certutilDownload
for /l %%T in (1,1,2) do (
  echo CertUtil attempt %%T/2 - !file!
  certutil.exe -urlcache -split -f "!url!" "!dir!\!file!.part"
  if exist "!dir!\!file!.part" call :verifyPart
  if not errorlevel 1 if exist "!dir!\!file!.part" (
    echo !fallbackHash!
    exit /b 0
  )
  if exist "!dir!\!file!.part" del /f /q "!dir!\!file!.part" >nul 2>&1
  if %%T lss 2 ping.exe -n 3 127.0.0.1 >nul
)
exit /b 1


:verifyPart
set "partMatch="
pushd "!dir!" || exit /b 1
for /f "delims=" %%H in ('certutil.exe -hashfile "!file!.part" SHA256') do (
  set "line=%%H"
  if /i "!line: =!"=="!expected!" set "partMatch=1"
)
popd
if not defined partMatch exit /b 1
exit /b 0

:verifyFile
set "match="
pushd "!dir!" || exit /b 1
for /f "delims=" %%H in ('certutil.exe -hashfile "!file!" SHA256') do (
  set "line=%%H"
  if /i "!line: =!"=="!expected!" set "match=1"
)
popd
if not defined match (
  echo [HASH FAILED OR UNAVAILABLE] !file!
  exit /b 1
)
echo [SHA256 OK] !file!
exit /b 0

rem ================= non-interactive required install =================
:autoRequired
set "autoRequired=1"
set "interactive="
call :doInstall
goto done

rem ================= install wizard =================
:doInstall
if /i not "!target!"=="Win7 SP1 x64" (
  echo !wrongOsInstall!
  exit /b 1
)
fltmc.exe filters >nul 2>&1
if errorlevel 1 (
  echo !needAdmin!
  exit /b 1
)
call :checkPendingReboot
if defined pendingReboot (
  echo !pendingList!
  echo !pendingEvidence!
  echo !pendingContinue!
  if defined autoRequired (
    echo Auto mode: Y
  ) else (
    choice.exe /c YN /n /m "Y/N "
    if errorlevel 2 exit /b 1
  )
)
echo !installIntro!
echo !certWarn!
set "stopWizard="
for %%N in (1 2 3) do (
  if not defined stopWizard call :installOne %%N required
)
if not defined stopWizard (
  call :detect
  if exist "!native!\ucrtbase.dll" (
    echo !skipUcrt!
  ) else (
    echo !offerUcrt!
    call :installOne 4 fallback
  )
)
if not defined autoRequired if not defined stopWizard call :installOne 5 optional
if not defined autoRequired if not defined stopWizard call :installOne 6 optional
if defined stopWizard exit /b 1
echo !wizardDone!
exit /b 0

:installOne
call :package %1 status
if not "!local!"=="!present!" (
  call :package %1 download
  if errorlevel 1 (
    set "stopWizard=1"
    exit /b 1
  )
)
call :package %1 check
if errorlevel 1 (
  set "stopWizard=1"
  exit /b 1
)
echo(
echo [!installKey!] !item%1!
echo !file!
if "%2"=="optional" (echo !optionalAsk!) else echo !installPrompt!
if defined autoRequired (
  if "%2"=="required" (
    echo Auto mode: Y
    goto runInstaller
  )
  exit /b 0
)
choice.exe /c YN /n /m "Y/N "
if errorlevel 2 exit /b 0
goto runInstaller

:runInstaller
echo !launching!
set "kind=msu"
if /i "!file:~-4!"==".exe" set "kind=exe"
if "!kind!"=="msu" (
  wusa.exe "!dir!\!file!" /quiet /norestart
)
if "!kind!"=="exe" if "!id!"=="net48" (
  start "DSH setup" /wait "!dir!\!file!" /q /norestart
)
if "!kind!"=="exe" if not "!id!"=="net48" (
  start "DSH setup" /wait "!dir!\!file!" /install /quiet /norestart
)
set "installRC=!errorlevel!"
if "!installRC!"=="0" (
  echo !installOk!
  exit /b 0
)
if "!installRC!"=="1638" (
  echo !installOk! - already installed
  exit /b 0
)
if "!installRC!"=="2359302" (
  echo !installOk! - already installed ^(WU_S_ALREADY_INSTALLED^)
  exit /b 0
)
if "!installRC!"=="-2145124329" if "!id!"=="kb2533623" goto checkLoaderApis
if "!installRC!"=="0x80240017" if "!id!"=="kb2533623" goto checkLoaderApis
if "!installRC!"=="3010" (
  echo !rebootNeeded!
  if defined autoRequired (
    echo Auto mode: stop for reboot.
    set "stopWizard=1"
    exit /b 1
  )
  if "%2"=="optional" exit /b 0
  choice.exe /c YN /n /m "Y/N "
  if errorlevel 2 set "stopWizard=1"
  exit /b 0
)
echo [INSTALL FAILED] exit=!installRC!
echo !installFail!
set "stopWizard=1"
exit /b 0

rem ================= pending reboot detection =================
:checkPendingReboot
set "pendingReboot="
set "pendingEvidence="
reg.exe query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager" /v PendingFileRenameOperations >nul 2>nul
if not errorlevel 1 (
  set "pendingReboot=1"
  set "pendingEvidence=  - PendingFileRenameOperations"
)
reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" >nul 2>nul
if not errorlevel 1 (
  set "pendingReboot=1"
  set "pendingEvidence=!pendingEvidence!  - CBS RebootPending"
)
reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" >nul 2>nul
if not errorlevel 1 (
  set "pendingReboot=1"
  set "pendingEvidence=!pendingEvidence!  - WindowsUpdate RebootRequired"
)
exit /b 0


:checkLoaderApis
findstr.exe /c:"AddDllDirectory" "!native!\kernel32.dll" >nul && findstr.exe /c:"SetDefaultDllDirectories" "!native!\kernel32.dll" >nul && findstr.exe /c:"RemoveDllDirectory" "!native!\kernel32.dll" >nul
if errorlevel 1 (
  echo !apiMissing!
  set "stopWizard=1"
  exit /b 1
)
echo !apiSatisfied!
exit /b 0


rem ================= detection =================
:detect
set "sources=built-in"
if exist mirrors.json set "sources=mirrors.json"
set "arch=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "arch=%PROCESSOR_ARCHITEW6432%"
set "view="
if /i "!arch!"=="AMD64" set "view=/reg:64"
set "os=Windows"
set "build=!unknown!"
set "sp="
set "nt=HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
for /f "tokens=2,*" %%A in ('reg.exe query "!nt!" /v ProductName !view! 2^>nul') do set "os=%%B"
for /f "tokens=2,*" %%A in ('reg.exe query "!nt!" /v CurrentBuildNumber !view! 2^>nul') do set "build=%%B"
for /f "tokens=2,*" %%A in ('reg.exe query "!nt!" /v CSDVersion !view! 2^>nul') do set "sp=%%B"
set "priv=!unknown!"
whoami.exe /groups 2>nul | findstr.exe /c:"S-1-16-8192" >nul && set "priv=!normal!"
fltmc.exe filters >nul 2>&1 && set "priv=!admin!"
set "target=!other!"
if "!build!-!arch!"=="7601-AMD64" if /i "!os:~0,9!"=="Windows 7" set "target=Win7 SP1 x64"
for %%N in (1 2 5) do set "sys%%N=!skip!"
for %%N in (3 4 6) do set "sys%%N=!absent!"
set "kbEvidence="
for %%I in (2533623 3063858 4474419 2999226 2670838) do set "kb%%I="
if "!target!"=="Win7 SP1 x64" (
  for %%N in (1 2 5) do set "sys%%N=!unknown!"
  set "cbs=HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\Packages"
  for /f "delims=" %%P in ('reg.exe query "!cbs!" !view! 2^>nul ^| findstr.exe /i /c:"Package_for_KB"') do (
    for /f "tokens=3 delims=_~" %%K in ("%%~nxP") do (
      for %%I in (2533623 3063858 4474419 2999226 2670838) do if /i "%%K"=="KB%%I" (
        for /f "tokens=3" %%S in ('reg.exe query "%%P" /v CurrentState !view! 2^>nul') do if /i "%%S"=="0x70" set "kb%%I=1"
      )
    )
  )
  if exist "%SystemRoot%\System32\wbem\wmic.exe" (
    for /f "tokens=2 delims==" %%K in ('wmic.exe qfe get HotFixID /value 2^>nul ^| findstr.exe /i /b "HotFixID=KB"') do (
      for %%I in (2533623 3063858 4474419 2999226 2670838) do if /i "%%K"=="KB%%I" set "kb%%I=1"
    )
  )
  if defined kb2533623 set "kbEvidence=1"
  if defined kb3063858 set "kbEvidence=1"
  if defined kb4474419 set "kbEvidence=1"
  if defined kb2999226 set "kbEvidence=1"
  if defined kb2670838 set "kbEvidence=1"
  if defined kbEvidence for %%N in (1 2 5) do set "sys%%N=!absent!"
  if defined kb2533623 set "sys1=KB2533623"
  if defined kb3063858 set "sys1=KB3063858"
  if defined kb4474419 set "sys2=KB4474419 - !revision!"
  if defined kb2999226 set "sys4=KB2999226"
  if defined kb2670838 set "sys5=KB2670838"
)
set "native=%SystemRoot%\System32"
if defined PROCESSOR_ARCHITEW6432 set "native=%SystemRoot%\Sysnative"
if exist "!native!\ucrtbase.dll" set "sys4=ucrtbase.dll"
set "vc=HKLM\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64"
for /f "tokens=3" %%V in ('reg.exe query "!vc!" /v Installed !view! 2^>nul') do if /i "%%V"=="0x1" (
  set "sys3=!installed!"
  for /f "tokens=3" %%R in ('reg.exe query "!vc!" /v Version !view! 2^>nul') do set "sys3=%%R"
)
for /f "tokens=3" %%V in ('reg.exe query "HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" /v Release !view! 2^>nul') do (
  set /a "release=%%V" >nul
  set "sys6=!oldnet!"
  if !release! geq 528040 set "sys6=4.8+"
  if !release! geq 533320 set "sys6=4.8.1+"
)
exit /b 0

rem ================= Chinese strings (CP936) =================
:chinese
set "title=DSH-Win7 前置包助手 | 可下载与安装，不自动重启"
set "normal=普通权限"
set "admin=管理员"
set "other=非目标环境，仅备包"
set "heading=编号 / 组件                     本地文件    系统检测结果"
set "present=已存在"
set "missing=未下载"
set "partial=未完成"
set "hint=未查到记录不等于未安装。文件存在不代表已安装或已校验。"
set "actions=8 下载必需包   9 下载全部   A 一键下载安装   7 校验   0 退出"
set "folder=本地目录"
set "attempt=下载尝试"
set "saved=已下载，未校验"
set "exists=已有文件，跳过下载，未校验"
set "failed=失败。请检查目录权限、安全策略、网络和 TLS。"
set "batch=下载进度"
set "summary=已就绪的本地文件数（未校验）"
set "item1=KB2533623 x64"
set "item2=KB4474419 v3"
set "item3=VC++ 14.44 x64"
set "item4=KB2999226 备用"
set "item5=KB2670838 建议"
set "item6=.NET 4.8 可选"
set "unknown=无法确认"
set "absent=未查到记录"
set "skip=非目标系统，不查此补丁"
set "revision=版本未确认"
set "certFallback=BITS 失败，改用系统自带 CertUtil 直连 HTTPS 兜底。"
set "certFailed=BITS 与 CertUtil 均失败，或兜底文件哈希不匹配。"
set "fallbackHash=CertUtil 曾报告错误，但固定 SHA-256 匹配。"
set "oldnet=低于 4.8"
set "installed=已安装，版本未确认"
set "writeError=目录不可写。请把 packages.cmd 复制到当前用户可写的本地目录。"
set "installKey=安装"
set "installIntro=将按顺序安装必需组件；每一步都用 Y/N 确认，不会自动重启。"
set "installPrompt=是否现在安装？Y=安装，N=取消"
set "needAdmin=安装需要以管理员身份运行的命令提示符。当前仍可仅下载。"
set "wrongOsInstall=仅允许在 Windows 7 SP1 x64 上安装。当前系统不是目标环境。"
set "launching=正在启动安装程序（不自动重启）"
set "installOk=安装程序返回成功"
set "rebootNeeded=安装程序返回 3010：需要重启。"
set "rebootContinue=建议先重启。仍要继续吗？Y=继续，N=停止并重启"
set "installFail=安装失败。请先处理该项后重新运行向导。"
set "apiSatisfied=KB2533623 不适用，但系统已包含 AddDllDirectory、SetDefaultDllDirectories、RemoveDllDirectory；要求已由后续更新满足。"
set "apiMissing=KB2533623 不适用，且未找到所需加载器 API。"
set "wizardDone=向导结束。若存在待重启项，请重启后再使用 DSH。"
set "skipUcrt=已存在 UCRT，跳过 KB2999226。"
set "offerUcrt=安装 VC++ 运行库后仍未检测到 UCRT。"
set "certWarn=本地文件未自动进行哈希核对；如需核对请先按 7。"
set "optionalAsk=这是可选项，是否在本机安装？Y=安装，N=跳过"
set "pendingReboot=检测到待重启操作。请先重启 Windows，再重新运行向导。"
set "pendingList=检测到以下待重启证据："
set "pendingContinue=检测到待重启操作。不建议继续安装。仍要继续吗？Y=继续，N=停止并重启"
exit /b 0
