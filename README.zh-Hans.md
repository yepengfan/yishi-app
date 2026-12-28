<p align="center"><a href="README.md">English</a> · 简体中文</p>

<p align="center"><img src="docs/images/app-icon.png" width="96" alt="一事 App 图标"></p>
<h1 align="center">一事</h1>
<p align="center"><b>做好眼下最该做的一件事。</b><br>为 iPhone 和 Mac 打造的待办清单与专注计时器，让你安心做事。</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/hero-light-zh.png">
    <img src="docs/images/hero-light-zh.png" alt="一事在 iPhone 和 Mac 上的任务页" width="980">
  </picture>
</p>

## 为什么用一事

多数计划工具让你忙着管理计划。一事让你专心把事情做完。打开就知道现在该做什么。任务需要计时，就点一下播放。每次计时都会如实记录这件事花了多久。

- **任务优先**。计时随你选。只用待办清单也一样顺手。
- **一眼看清**。用形状和颜色代替文字，重点一目了然。
- **原生体验**。用 SwiftUI 为 iPhone 和 Mac 打造，通过你自己的 iCloud 同步。

## 你可以做什么

### 用四象限安排任务

按重要程度和紧急程度整理任务。把大任务拆成小步骤，像在 Apple 提醒事项里一样设置重复，添加备注，也可以手动调整今天的任务顺序。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/tasks-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/tasks-light-zh.png">
    <img src="docs/images/tasks-light-zh.png" alt="iPhone 上的任务列表和四象限雷达图" width="430">
  </picture>
</p>

### 转动表盘，开始专注

转动表盘设置时长。即将开始的会议会显示在表盘边缘，让你知道自己还有多少可用时间。提前结束或超时都可以，一事会记录实际用时。在 iPhone 上，可以把休息时间以「正念分钟」存入 Apple 健康。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/timer-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/timer-light-zh.png">
    <img src="docs/images/timer-light-zh.png" alt="iPhone 上的专注和休息计时画面" width="680">
  </picture>
</p>

### 看看一天的时间花在哪儿

在日程页，日历安排和实际用时并排显示。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/schedule-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/schedule-light-zh.png">
    <img src="docs/images/schedule-light-zh.png" alt="iPhone 和 Mac 上的日历安排与实际专注用时" width="980">
  </picture>
</p>

### 按空闲时间安排队列

给阅读清单或其他队列设定时间预算。一事会从预算尚有剩余的队列中推荐下一项。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/queue-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/queue-light-zh.png">
    <img src="docs/images/queue-light-zh.png" alt="iPhone 上带有时间预算的队列" width="430">
  </picture>
</p>

### 随手可用

在锁定屏幕和灵动岛上查看实时活动，也可以用主屏幕和桌面小组件，或 Mac 菜单栏计时器。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/always-at-hand-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/always-at-hand-light-zh.png">
    <img src="docs/images/always-at-hand-light-zh.png" alt="锁定屏幕的实时活动、接下来小组件和 Mac 菜单栏面板" width="980">
  </picture>
</p>

## 接下来

以下内容都还没有动工，也没有时间表。详见[路线图](docs/roadmap.md)。

- **登录可选**。用 Apple 或 Google 账号登录后，数据通过我们自己的 AWS 后端同步。不登录，也能在一台设备上照常使用。
- **MCP**。借助这一开放标准，外部工具可以读取并规划你的任务。
- **AI 时长估算**。从你自己的历史用时中学习。只有评估证明它比现在的简单估算更准，才会上线。
- **上架 App Store**。

## 如何体验

一事目前通过 TestFlight 进行内部测试。需要 iOS 27、iPadOS 27 或 macOS 26。支持英语和简体中文。

## 技术实现

使用 SwiftUI，iPhone 和 Mac 共用 Swift Package，并采用 CloudKit 同步、EventKit、HealthKit、WidgetKit 和 ActivityKit。计划中的 AWS 后端会保存登录用户的数据，为他们取代 iCloud 同步，并运行 MCP 服务和 AI 时长估算。这个后端目前还不存在。参见[架构](docs/architecture.md)和[设计系统](docs/design-system.md)。

构建、测试与贡献指南见 [docs/development.md](docs/development.md)。
