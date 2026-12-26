# Sigma Sports

[![License MITNC-1.1](https://img.shields.io/badge/license-MITNC--1.1-blue)](LICENSE)
[![Build Android and macOS](https://github.com/ppx123-web/sigma-sports/actions/workflows/build.yml/badge.svg)](https://github.com/ppx123-web/sigma-sports/actions/workflows/build.yml)

用 Flutter 整理一周训练、查看负荷和恢复趋势，并借助 AI 复盘。无需部署局域网服务器。

| 平台 | 功能 | 构建产物 |
| --- | --- | --- |
| [Android](apps/rally_android/README.md) | 多运动记录、跑步和骑行分析、羽毛球本机视频复盘、周报视频、训练日历和教练 | ARM64 预览 APK |
| [macOS](apps/flutter_app/README.md) | Intervals.icu 账户同步、周看板、训练与分段详情、趋势、恢复和 DeepSeek 教练 | 包含 Sigma Sports.app 的 ZIP |

手机端的羽球视频复盘、媒体库、周报导出和后台队列使用 Android 原生组件。桌面版侧重于账户数据分析。两个客户端需要分别连接账户，本机视频和凭证不会跨设备同步。

## 获取安装包

从 [GitHub Releases](https://github.com/ppx123-web/sigma-sports/releases) 下载历史版本，或直接下载最新版。

[Android ARM64 APK](https://github.com/ppx123-web/sigma-sports/releases/latest/download/Sigma-Sports-Android-arm64-preview.apk) · [macOS ZIP](https://github.com/ppx123-web/sigma-sports/releases/latest/download/Sigma-Sports-macOS.zip) · [SHA-256 校验](https://github.com/ppx123-web/sigma-sports/releases/latest/download/SHA256SUMS)

每次推送到 main、推送 v 开头的标签或手动运行主分支工作流后，[GitHub Actions](https://github.com/ppx123-web/sigma-sports/actions/workflows/build.yml) 在两个平台都构建并校验成功后自动发布。新版本首次使用版本标签（如 `v2.3.0`），同版本的新提交追加构建号（如 `v2.3.0-build.4`）。已发布的文件不会被重跑覆盖。拉取请求只构建和测试。Release 附件独立保留，不受 Actions 临时产物 14 天期限影响。

- Android 预览版使用独立包名 `cn.rallylab.rally_review.preview`，可与个人签名的版本并存。CI 在独立环境中使用临时签名，不同运行的预览版可能无法直接覆盖升级。清除或卸载预览版会丢失其本地数据。
- macOS 使用本机临时签名，未使用 Developer ID 公证。解压应用 ZIP 后可看到 `Sigma Sports.app`。macOS 可能会提示无法验证开发者。仅运行自己确认可信的构建。

## 从源码构建

在仓库根目录使用 Flutter 3.50.2、Python 3 和 Bash。Android 需要 JDK 21、Android SDK 36 和 curl。macOS 需要安装完整 Xcode 并完成首次启动配置。

```sh
# 在 Linux 或 macOS 构建 Android 预览版
./scripts/build-android.sh

# 在 Mac 上构建桌面版
./scripts/build-macos.sh
```

产物保存在 `dist/`。两个脚本都会检查包内容。Android 脚本下载固定版本的 [TrackNetV3 与 RTMO-s 模型](https://huggingface.co/jinergenkai/badminton-analysis-web/tree/a291e883f3d384f1f6ed4a63c683d9ea25a519b4)，按 SHA-256 校验，模型来源和许可随 [APK 资源](apps/rally_android/android/app/src/main/assets/licenses/) 一起分发。仓库仅包含下载脚本，未包含模型权重。

## 隐私与贡献

- 默认媒体库为空。照片和视频由用户在 Android 设备上选择导入。源码和安装包均不提供比赛视频。
- 在应用设置里输入个人的 Intervals.icu 和 AI 服务密钥。无需给 CI 配置 API Key、签名证书或生产密钥。发起 AI 复盘会将相应的文字和训练指标发送到选定服务。
- 提交前运行 `python3 scripts/check_public.py` 检查 Git 文件列表，并用 `gitleaks dir --redact .` 复核干净的源码副本。不要提交个人训练、导出文件、本机配置或密钥。


## 许可证

本项目原创代码和文档采用 [MITNC-1.1（MIT + No Capture）](LICENSE)，标识为 `LicenseRef-MITNC-1.1`。使用、修改与分发请遵守[上游规范](https://github.com/the-shop/mitnc/tree/v1.1)和本项目许可证的全部条款。Android APK 和 macOS 应用包均附带完整许可文本。

第三方库、工具和模型保留各自的许可。TrackNetV3 和 RTMO-s 的许可分别见 [TrackNetV3](apps/rally_android/android/app/src/main/assets/licenses/TrackNetV3.txt) 和 [MMPose](apps/rally_android/android/app/src/main/assets/licenses/MMPose.txt)。
