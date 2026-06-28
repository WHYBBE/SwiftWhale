# SwiftWhale

> 由 GLM 5.1/GLM 5.2 + OpenCode Vibe Coding 而成

<p align="center">
  <img src="docs/icon.png" alt="SwiftWhale 图标" width="128">
</p>

[English](README.md)

macOS SwiftUI 图形界面应用，用于管理 Apple [`container`](https://github.com/apple/container) CLI。在 Apple Silicon 上以原生、中英双语界面管理 Linux 容器和容器虚拟机。

## 界面截图

### 容器

![容器（中文）](docs/preview-container-cn.png)

### 容器虚拟机

![虚拟机（中文）](docs/preview-machine-cn.png)

### 镜像

![镜像（中文）](docs/preview-image-cn.png)

### 系统

![系统（中文）](docs/preview-system-cn.png)

## 功能

- **容器** — 列表、创建、运行、启动/停止/终止、删除、查看资源占用和日志、进入运行中的容器
- **容器虚拟机** — 列表、创建、启动、停止、删除、修改配置（CPU、内存、home-mount、虚拟化、内核）、终端连接
- **镜像** — 列表、拉取、删除、标记、查看详情（摘要、媒体类型、标注、共享同一摘要的其他标签）
- **网络** — 列表、创建、删除、查看详情
- **卷** — 列表、创建、删除、查看详情
- **构建器** — 启动/停止/删除 BuildKit 构建器、从 Dockerfile 构建镜像（自定义标签、目录选择、禁用缓存）
- **仓库** — 列出登录信息、登录（通过终端输入密码）、注销
- **系统** — 健康信息、磁盘使用、服务启停、内核信息、系统日志

### 终端集成

- 可配置默认终端应用（自动扫描 Terminal、iTerm2、Warp、Ghostty、Kitty、Alacritty、WezTerm）
- 快速连接 — 一键用保存的默认配置连接终端
- 执行对话框 — 自定义命令、root/用户切换、工作目录、环境变量
- 保存 / 重置默认执行配置

### 界面

- 语言热切换（英文 / 简体中文 / 跟随系统），无需重启
- 主题热切换（浅色 / 深色 / 跟随系统），无需重启
- NavigationSplitView 侧边栏导航
- 非干扰式 Toast 操作结果提示
- 所有 CLI 操作带加载状态和超时保护

## 系统要求

- macOS 26+（利用新的虚拟化和网络功能）
- Apple Silicon
- 已安装 [`container`](https://github.com/apple/container) CLI 并至少运行过一次 `container system start`

## 构建

```bash
swift build
```

## 运行

```bash
swift run SwiftWhale
```

或直接运行编译后的二进制文件：

```bash
.build/debug/SwiftWhale
```

## 架构

- **SwiftUI** + **Swift 6**（严格并发）
- **XPC** — 直接与 `container` 服务通信（`com.apple.container.apiserver`、`com.apple.container.core.container-core-images`、`com.apple.container.core.machine-apiserver`）
- **CLI 回退** — 容器/虚拟机生命周期操作（启动、停止、删除、开机）通过 `Process` 调用 `container` CLI，带超时保护
- **SPM** — Swift Package Manager，单一可执行目标，资源打包

## 开源协议

[MIT](LICENSE)

## 项目状态

本项目处于早期开发阶段，GUI 目前能满足一些简单的容器管理需求，但许多功能尚不完善。如遇到 Bug、有新的需求或好的建议，请[提交 Issue](https://github.com/0x574859/SwiftWhale/issues)。感谢使用 SwiftWhale！
