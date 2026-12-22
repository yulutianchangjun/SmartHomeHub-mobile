# SmartHomeHub 智能家居 移动端（Flutter）

SmartHomeHub 智能家居系统的 Android 客户端，使用 Flutter 3.47.6 / Dart 3.13.5、
Flutter Riverpod 与 Material 3。客户端只访问后端 REST 与 STOMP over WebSocket，
**不连接 MQTT Broker、不直接操作 GPIO**。

## 已实现

- 登录与恢复会话：登录页可填写服务器地址（默认 `http://10.0.2.2:8080`，即 Android
  模拟器访问宿主机的地址）；令牌、用户信息和过期时间写入
  `flutter_secure_storage`，服务器地址写入 `SharedPreferences`；不把密码、Token
  写日志。过期/401 会清会话并提示重新登录。
- 五个主页面：**总览、环境、控制、自动化、设置**。
  - 总览：设备与在线状态、最新环境读数、常用控制、事件与设备健康。
  - 环境：实时指标与历史曲线（`fl_chart`），查询 `raw / 1m / 1h` 聚合。
  - 控制：设备七项能力（风扇、氛围灯电源/亮度/颜色、蜂鸣器、OLED、
    手动/自动模式）及命令历史。命令提交后先显示进行中，最终以命令状态
    推送/查询结果为准，不把 HTTP 202 当作执行成功。
  - 自动化：规则列表/启停/删除/编辑（含触发条件、迟滞、冷却、动作与 version
    乐观锁），以及自动化执行日志。启停、写操作仅 ADMIN 显示。
  - 设置：服务器地址、当前账户、设备配置（ADMIN）、管理员操作日志入口、退出登录。
- 实时连接：`/ws/v1` STOMP 1.2，`CONNECT` 带 Bearer 令牌、订阅
  `/topic/events`；处理回执、`epoch`/`sequence`、重连退避与重连后重新拉快照。
  断线/重连/认证失败有可见状态；无 WS 时设备状态按 REST 轮询回退，不把旧数据
  变成“在线”。
- 错误与空态：加载中、空列表、请求失败、离线、权限不足等状态均有对应 UI。
  令牌过期与会话恢复逻辑在 `state/session_controller.dart`。

## 目录

```text
lib/
  main.dart                      应用入口、ProviderScope、MaterialApp
  core/error/                    统一 ApiException / NetworkException
  core/network/                  Dio 客户端、服务器地址规范化
  core/storage/                  安全会话存储（含测试用内存实现）
  core/websocket/                STOMP 帧编解码、WS 事件模型
  data/                          DTO 与 SmartApi（全部 REST 端点）
  state/                         session / realtime / device / automation / operation log
  pages/                         login、app_shell、dashboard、environment、control、
                                 automation、rule_editor、settings、operation_log_page
  theme/ utils/ widgets/         Material 3 主题、格式化、共用控件
test/                            26 个 unit/widget 用例
```

## 运行

```powershell
cd mobile_code
flutter pub get
flutter run                         # 连接真机/模拟器
```

在后端可达的网络下，登录页的服务器地址填后端根地址，例如
`http://192.168.1.10:8080` 或 `http://10.0.2.2:8080`；应用会自动去掉误填的
`/api/v1` 并换成 `ws/v1` 地址。默认使用设备能力与当前用户权限决定可操作内容；
管理员操作日志接口只对 ADMIN 展示。`android:usesCleartextTraffic="true"` 是为了
本地 HTTP 联调，生产环境必须改成 HTTPS/WSS。

## 验证命令

在 `mobile_code` 下执行：

```powershell
E:\DevTools\Dart_JDK\flutter\bin\dart.bat format --output=none --set-exit-if-changed lib test
E:\DevTools\Dart_JDK\flutter\bin\flutter.bat analyze --no-pub
E:\DevTools\Dart_JDK\flutter\bin\flutter.bat test --no-pub --reporter expanded
E:\DevTools\Dart_JDK\flutter\bin\flutter.bat build apk --debug --no-pub
```

本轮实际结果（2026-12-22）：

- `dart format --output=none --set-exit-if-changed lib test`：32 文件，0 changed，退出码 0。
- `flutter analyze --no-pub`：`No issues found!`，退出码 0。
- `flutter test --no-pub --reporter expanded`：**26/26 通过**（STOMP 编解码 6、
  服务器地址/重连/WS 事件协议 8、会话恢复与过期 7、登录页 widget 4、
  五页签 AppShell smoke 1），退出码 0。
- `flutter build apk --debug --no-pub`：成功，产出
  `build/app/outputs/flutter-apk/app-debug.apk`，174,727,489 字节，
  SHA-256 `2A1F2E1851372BB0A1F0FB8E8E0083FC2405441B42488F0559066DEBD1AF8BF4`。
  日志、APK 校验信息和 manifest badging 在
  [docs/development/evidence/phase5](https://github.com/yulutianchangjun/SmartHomeHub-docs/tree/main/development/evidence/phase5)，
  完整说明见 [PHASE5_VERIFICATION.md](https://github.com/yulutianchangjun/SmartHomeHub-docs/blob/main/development/PHASE5_VERIFICATION.md)。

## 已知边界与构建注意

- **本轮没有 Android 真机或模拟器**：只验证了 analyze、单元/widget 测试与 debug
  APK 构建，没有在设备上安装运行、看截图或做真实后端 UI 端到端。
- 本机 Gradle 代理与 pub cache 在 C: 盘/项目在 E: 盘造成的 Android 构建问题已
  记录在验证文档。为稳定构建，`android/gradle.properties` 设置了
  `kotlin.incremental=false`。若 `~/.android` 不可写，可把
  `ANDROID_USER_HOME` 指到可写目录（如仓库内已忽略的
  `.android-user-home`）再构建；不要把 keystore、Token 或密码提交。
- `desktop_code` 不在本阶段范围；`docs/protocol` 与后端接口是本客户端的契约，
  本轮未修改任何后端或协议文件。

参考：[文档索引](https://github.com/yulutianchangjun/SmartHomeHub-docs/blob/main/README.md)、
[REST API](https://github.com/yulutianchangjun/SmartHomeHub-docs/blob/main/api/REST_API.md)、
[WebSocket 协议](https://github.com/yulutianchangjun/SmartHomeHub-docs/blob/main/api/WEBSOCKET_PROTOCOL.md)。
