# Hobo 1.19.4

这一版集中修复 Live 图保存、信息流显示与回顶、多账号 WebView 登录态同步、草稿箱生命周期、评论区按时间排序楼中楼、视频播放/下载、同城与关注人机验证等问题，并新增铁粉 / 金粉 / 钻粉头衔标识。

## 安装

| 文件 | 适用 |
| --- | --- |
| `hobo-1.19.4-arm64.apk` | arm64 手机 / 平板（AOT，推荐） |

- 应用名 **Hobo**，包名 `com.hobo.app`，`versionName=1.19.4`、`versionCode=33`
- minSdk 24（Android 7.0）/ targetSdk 36
- **使用 debug 签名**，仅供测试与自装；正式分发请自行签名
- 可直接覆盖 1.19.3 升级

```powershell
adb install -r hobo-1.19.4-arm64.apk
```

## 重点更新

### 1. 视频播放与下载修复

- **快照过期链接秒开**：信息流续看快照 / 收藏 / 历史里的视频签名过期时，播放页在初始化 ExoPlayer 之前直接回源刷新新鲜地址，不再逐档卡 3 秒等待 403 后才起播；分组页多清晰度（4~7 档 `playback_list`）同样不再长时间黑屏缓冲。
- **轻量预检与双源刷新**：新增 2 字节 Range 预检与跳转 HTTPS 升级，100ms 内跳过 403/404 死链，并为播放初始化加上超时保护；刷新详情改为移动端 `m.weibo.cn/statuses/show` 与桌面端 `weibo.com/ajax/statuses/show` 双源互备，兼容 `story` / 带 `media_info` 的分组视频卡片，低于 720p 同样优先 H.264，修复同一视频多清晰度重复条目。
- **下载 403/404 自动回源重试**：播放页与卡片菜单保存视频时复用当前有效播放直链与请求头；遇到过期或 403/404 自动刷新详情并按档位回退重试，同时校验 MP4 容器头避免保存错误页。

### 2. 关注等操作的人机验证修复（#11）

- 微博旧版 `/api/captcha/show` 图片验证码接口已下线（固定返回 404）；本次升级 `VerificationRequired` 解析响应里的 `extra`（网易易盾 / 极验 `captcha_id`）、`validate_type` 与 `verifyUrl`。
- 弹窗改用带当前账号登录态的内嵌 WebView（`baseUrl: https://m.weibo.cn/`）加载微博官方 `validate-loader.umd.cjs`（并支持易盾 / 极验脚本回退），用户完成交互验证后自动把验证凭据合并进原请求重发；未下发 `captcha_id` 或组件受阻时提供一键「前往网页验证」兜底。

### 3. 同城（附近）功能修复

- 修复 `Api.url` 丢弃基准 URL 原有查询参数导致 `trendtop` 缺少 `containerid=102803_2222` 而返回空列表的问题。
- 修复同城翻页因服务端返回相同 `max_id` 导致命中旧页磁盘缓存提前到底的问题，改为按页码游标持续翻页。
- 修复独立同城页 `NearbyPage` 首次进入未 `setState` 一直卡在加载圈、城市选择弹窗高亮写死的问题；首页「附近」栏支持感知城市切换自动刷新，并在顶部提供快捷「切换城市」入口。

### 4. 动态照片（Live 图）保存修复（#9）

- 修正 `MotionPhotoPacker` 的 XMP 命名空间、MPF 偏移量与尾部写入结构，确保导出的 Motion Photo JPEG 在系统相册正确识别为动态照片；补充 Android JUnit 单元测试覆盖打包格式校验。

### 5. 信息流显示不全与回顶体验优化（#17）

- 修复「特别关注」与部分博主主页（桌面端 `mymblog` 与移动端分页衔接）信息流显示不全的问题，完整保留翻页游标并持续加载。
- 优化点击/双击底栏与胶囊回顶体验：深刷列表时跳过中间离屏卡顿段平滑回顶，双击到顶后再刷新并浮出顶部刷新药丸。

### 6. 多账号切换与退出登录同步 WebView 登录态（#18）

- 切换账号、添加账号及退出登录时统一清理并重新写入 Android `CookieManager` / `WebStorage` 凭据，保证内置网页、超话、投票等页面始终与当前账号一致；配置 Android 备份规则排除本地凭据文件。

### 7. 草稿箱发布与纯图片草稿修复（#19）

- 从草稿箱打开并发布成功后按 `draftTime` 精确删除来源草稿（普通新建发布不会误删旧草稿）。
- 修复纯图片草稿提示保存成功却未落盘的问题，补齐图片持久化、删除时清理孤立文件及原子写盘保护。

### 8. 评论区按时间排序楼中楼修复 & 铁粉头衔标识

- 修复评论区按时间排序时无法正确拉取与展示楼中楼回复的问题。
- 新增铁粉 / 金粉 / 钻粉头衔标识解析（`comment_badge` 与 `user.fansIcon`）与渲染，覆盖评论区、正文卡片与通知列表。

## 测试情况

- `flutter analyze --no-fatal-infos`：0 error / 0 warning / 0 新增 info
- `flutter test`（54 个测试文件，含 `tablet_layout_test.dart` 全部 24 项断言）：**315/315 通过**（既有 `comment_pics_render_test.dart` 依赖本地缺失样本文件，未计入）
- `packages/prism_ui`：`flutter analyze` 0 issue，`flutter test` **357/357 通过**
- Android Gradle 单测（`MotionPhotoPackerTest`）：**5/5 通过**
- 雷电模拟器（Android 14）：在「关注」与「好友圈」实测过期快照视频 1 秒内首帧起播（零 403/404 报错），点击下载正常保存到 `Movies/Hobo/`

## 升级说明

- 直接覆盖安装即可（`versionCode 33 > 32`）
- 覆盖安装保留登录态与设置
