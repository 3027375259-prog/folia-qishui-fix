# folia-qishui-fix

修复 Folia 桌面版（Windows）登录汽水音乐后，播放时提示「汽水未返回音频」的问题。

一个 BAT 文件，双击即用，不需要安装任何东西。

| | |
|---|---|
| 系统 | Windows 10 / 11（用系统自带的 PowerShell 5.1） |
| Folia | 0.8.x 桌面版，**0.8.2 已验证** |
| 改动 | 只改 1 个文件，自动备份，可一键还原 |
| 许可证 | [MIT](LICENSE) |

[English](#english)

---

## 目录

- [这是什么问题](#这是什么问题)
- [使用方法](#使用方法)
- [打补丁时会发生什么](#打补丁时会发生什么)
- [打完补丁的效果](#打完补丁的效果)
- [确认是否生效](#确认是否生效)
- [还原](#还原)
- [常见问题](#常见问题)
- [它是怎么修的](#它是怎么修的)
- [脚本做了什么、没做什么](#脚本做了什么没做什么)
- [English](#english)
- [许可证与说明](#许可证与说明)

---

## 这是什么问题

2026 年 12 月初起，Folia 的汽水音乐源播放失败，界面提示「汽水未返回音频」，日志里对应这一行：

```text
[OnlineFailure] audio qishui no-audio {"operation":"audio","provider":"qishui","case":"no-audio","errorCode":"not-playable"} OnlineProviderError: Qishui returned no player information
```

登录本身是好的：搜索、歌单、红心、歌词都能读，只有「取播放地址」这一步拿不到结果。

原因是汽水服务端调整了接口。Folia 按 id 取歌曲记录的 `/media/mget/` 不再附带 `player_info`（播放地址在这一部分），而 `/search/` 对同一首歌仍然返回它。Folia 只在 `media/mget` 里找，找不到就报错。

本补丁给 Folia 自带的汽水模组补上一步：`media/mget` 没给 `player_info` 时，用这首歌自己的歌名和歌手去 `search` 找回同一个 id 的 `player_info`，再交给原来取地址的代码。其余代码不动。

相关：[Folia issue #1389](https://github.com/chthollyphile/folia-major/issues/1389)

## 使用方法

### 第 1 步：下载

两种方式任选：

- 点本页右侧 **Releases**，下载 `folia-qishui-fix.bat`；
- 或点绿色 **Code** 按钮 → **Download ZIP**，解压后取出 `folia-qishui-fix.bat`。

**不要在网页上打开脚本后复制代码保存。** BAT 需要保持 Windows 行尾，复制粘贴会把它弄坏。

下载后可以核对文件的 sha256（v1.0）：

```text
32e3060d5d602f6e2a1259537581e6106a9b30bbe27ce7a713a20ce288f15b3a
```

```powershell
Get-FileHash .\folia-qishui-fix.bat -Algorithm SHA256
```

### 第 2 步：运行

- **双击** `folia-qishui-fix.bat`。脚本会自动找到 Folia，打补丁，最后问你是否自动重启 Folia。
- 没自动找到时，把 **Folia 的安装文件夹**（里面有 `Folia.exe`）拖到脚本图标上。

Folia 开着也可以打补丁，补丁在重启 Folia 后生效。

### 命令行用法

```bat
folia-qishui-fix.bat                   自动查找 Folia 并打补丁
folia-qishui-fix.bat "D:\Apps\Folia"   给指定的安装打补丁
folia-qishui-fix.bat -Check            只检查、只报告，不改任何文件
folia-qishui-fix.bat -Restore          还原成原版文件
folia-qishui-fix.bat -Help             查看用法
```

| 选项 | 作用 |
|---|---|
| `-Check` | 只检查，不改文件 |
| `-Restore` | 把原版 `index.cjs` 换回来 |
| `-Yes` | 所有询问都回答「是」 |
| `-NoRestart` | 不关闭、不启动 Folia |
| `-Help` | 用法 |

路径可以写成 Folia 的安装文件夹、`Folia.exe`、`resources` 文件夹或 `index.cjs` 本身。

退出码：`0` 完成或无需处理，`1` 出错，`2` 没找到 Folia，`3` 文件和补丁对不上，`4` 你取消了。

## 打补丁时会发生什么

1. **定位**：从注册表的卸载项、正在运行的 Folia 进程、默认安装目录里找 Folia。找到多个会列出来让你选。
2. **核对**：看文件是否已经打过补丁，三个插入点是否唯一，文件是否为已验证的 0.8.2 原版。版本不同会给出提示并询问是否继续。
3. **备份**：原文件备份为同目录的 `index.cjs.qishui-fix.orig`。
4. **写入**：写入补丁，然后比对 sha256，对不上会自动换回原文件。
5. **重启**：Folia 在运行时会询问是否自动重启。先请求关闭窗口，12 秒内没退出再问一次是否强制结束。

成功时的输出：

```text
Folia：  D:\Apps\Folia（版本 0.8.2）
目标：  D:\Apps\Folia\resources\builtin-mods\qishui\index.cjs
状态：  原版文件，Folia 0.8.2（这个版本的补丁效果已经验证过）。

开始打补丁：
  1/3 备份原文件  D:\Apps\Folia\resources\builtin-mods\qishui\index.cjs.qishui-fix.orig  （sha256 17a87dfe08eb）
  2/3 写入补丁    54901 → 57815 字节
  3/3 校验        sha256 c32052d383eb，新增代码已在文件中

补丁完成。重启 Folia 后播放汽水音乐：
  非会员歌曲  整首播放
  会员歌曲    一段试听片段（Folia 会显示试听提示）
```

## 打完补丁的效果

| 歌曲类型 | 结果 |
|---|---|
| 非会员歌曲 | 整首播放，标准音质（约 65 kbps AAC） |
| 会员歌曲 | 一段试听片段（实测约 30–60 秒），Folia 显示试听提示 |
| 搜索里找不到的歌（已下架、过于冷门） | 仍然提示「未返回音频」 |

会员歌曲只有片段，是因为服务端只给出片段的明文地址，Folia 本来就不解密整首音频。这一点补丁改变不了。

每首歌播放时发 3 个请求（取曲目、搜索、取地址），同一首 30 分钟内不重复搜索。

## 确认是否生效

重启 Folia 后播放一首汽水音乐，在 Folia 的运行日志里（设置里搜索「运行日志」）能看到这两行：

```text
[Qishui] /media/mget/ gave no player_info; recovered it from search
[Qishui] Plaintext audio issued: quality=standard preview=false
```

会员歌曲的第二行是 `preview=true`。

文件的 sha256 对照：

| 文件 | sha256 |
|---|---|
| 原版（Folia 0.8.2 自带，54901 字节） | `17a87dfe08ebaa85b650b5260c648b037283d9950f70ed18960c7276826d2f3c` |
| 打补丁后（57815 字节） | `c32052d383eb304179d54207ab40efb20400003d3aa4f49e12036a3dc311213e` |

## 还原

任选一种：

- 运行 `folia-qishui-fix.bat -Restore`，然后重启 Folia；
- 或把 `index.cjs.qishui-fix.orig` 改名回 `index.cjs`；
- 或重新安装 Folia。

Folia 升级会覆盖补丁，升级后重新运行一次脚本即可。

## 常见问题

**提示「文件和补丁对不上」（退出码 3）**
你这个版本的汽水模组和 0.8.2 结构不同。官方新版本可能已经修复了这个问题，先直接试播。仍然「未返回音频」的话，在本仓库提 Issue，附上 Folia 版本号。脚本没有改动任何文件。

**提示「没有自动找到 Folia」（退出码 2）**
把 Folia 的安装文件夹拖到脚本图标上，或在命令行里写 `folia-qishui-fix.bat "D:\你的\Folia"`。补丁要求安装目录里有 `resources\builtin-mods\qishui\index.cjs`。

**「Windows 已保护你的电脑」或杀毒软件拦截**
脚本会启动 PowerShell，这是这类报警的常见原因。脚本内容全部是明文，可以打开看。点「更多信息」→「仍要运行」。

**浏览器下载的文件被标记**
右键 → 属性 → 勾选「解除锁定」。

**打完补丁仍然「未返回音频」**
按顺序查：
1. 有没有完全退出 Folia 再打开。关窗口后 Folia 会缩到托盘，要在托盘图标上右键 → 退出。
2. 运行 `-Check`，看状态是不是「已经打过补丁」。
3. 换一首非会员歌曲试。会员歌曲只有试听片段。
4. 服务端再次调整了接口，补丁失效。在本仓库提 Issue。

**提示没有权限写入**
右键脚本 → 「以管理员身份运行」。

**Folia 更新以后**
补丁被覆盖，重新运行一次脚本。

## 它是怎么修的

2026-12-05 用 Folia 0.8.2 实测的结果：

| 请求 | 返回 |
|---|---|
| `/media/mget/`（Folia 取播放地址用的接口） | HTTP 200，有曲目记录，没有 `player_info` |
| `/media/mget/` 改为带账号凭据 | `28001003` 鉴权失败，这个接口只认客户端令牌 |
| `/search/` | 每首歌都带 `player_info` |
| `/feed/song-tab/` 推荐流 | 带 `player_info` |
| `/playlist/detail/` 歌单详情 | 不带 |

所以修复方式是换一个入口拿 `player_info`：

- 补丁加在 `resources\builtin-mods\qishui\index.cjs`（汽水模组的主进程包）里，新增一个 `withPlayer` 步骤，`audio` 操作改调用它。
- 按「歌名 + 歌手」搜索，再按 id 匹配。抽样 30 首，第一页找回 28 首；找不到时改用歌名再搜，最多翻 3 页。
- 非会员歌曲的 `player_info` 里有整首的地址；会员歌曲只有 `preview` 部分的地址，原有的取地址逻辑会自动走这一段并带上试听标记。
- 取到地址后的流程和 Folia 原来完全一样。

实测：在一个登录了的非会员账号上，红心列表抽 12 首，12 首都拿到了音频。

## 脚本做了什么、没做什么

**做了：**
- 读取注册表里的卸载项和进程列表，用来找 Folia；
- 读取、备份、改写 `resources\builtin-mods\qishui\index.cjs` 这一个文件；
- 在你同意后关闭并重新启动 Folia。

**没做：**
- 不访问网络；
- 不读取 Folia 的配置、登录信息或任何账号数据；
- 不安装任何东西，不建计划任务、服务或启动项；
- 默认不需要管理员权限。

脚本只存在于一个文件里，BAT 外壳负责启动内嵌的 PowerShell 部分，全部逻辑都在这个文件中，可以直接打开看。

## English

Folia for Windows fails to play Qishui Music (汽水音乐) tracks and shows "汽水未返回音频" (no audio returned). Since early December 2026 the service's `/media/mget/` endpoint no longer attaches `player_info` (the play-address part) to track records, while `/search/` still returns it for the same track id. The patch adds one step to Folia's built-in Qishui mod: when the by-id record carries no `player_info`, it is recovered from a search by the track's own name and artists.

- **Requirements**: Windows 10/11, Folia 0.8.x desktop build (verified with 0.8.2).
- **Usage**: download `folia-qishui-fix.bat` from Releases and double-click it. Drag the Folia folder onto the script if it is not found automatically.
- **Options**: `-Check` (report only), `-Restore` (undo), `-Yes`, `-NoRestart`, `-Help`.
- **Result**: non-member tracks play in full; member-only tracks play as a preview clip.
- **Footprint**: edits `resources\builtin-mods\qishui\index.cjs` only, keeps a backup next to it, does not use the network and does not read account data.

## 许可证与说明

- 本仓库的脚本和文档以 [MIT 许可证](LICENSE) 发布。
- 补丁在你的电脑上修改 Folia 自带的文件。修改后的 `index.cjs` 仍然是 [Folia](https://github.com/chthollyphile/folia-major)（AGPL-3.0）的一部分。本仓库不包含 Folia 的代码。
- 这是非官方补丁，与 Folia 作者、汽水音乐无关。它使用你自己的登录，只播放服务端明文返回的地址。
- 补丁依赖 `/search/` 继续返回播放信息。服务端再次调整接口时会失效，届时需要新的补丁。
