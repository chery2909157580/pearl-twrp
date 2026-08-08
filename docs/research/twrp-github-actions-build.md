# TWRP Recovery 在 GitHub Actions 上编译：公开仓库与 Workflow 最佳实践调研

> 调研时间：2025-01-24  
> 调研范围：使用 minimal-manifest-twrp/platform_manifest_twrp_aosp (twrp-12.1) 在 GitHub Actions ubuntu-22.04 runner 上构建 TWRP recovery

---

## 1. 核心仓库与 Workflow 参考

### 1.1 azwhikaru/Action-TWRP-Builder（原始仓库，2.7k+ forks）

- **仓库地址**: https://github.com/azwhikaru/Action-TWRP-Builder
- **Workflow 文件**: `.github/workflows/Recovery Build.yml`
- **辅助脚本**: `scripts/convert.sh`（将 `.dependencies` 文件转为 local manifest XML）
- **特点**: 最广泛使用的 TWRP Actions 构建模板，支持 TWRP 和 SHRP

### 1.2 kinguser981/TWRP-Recovery-Builder-2024（2024-2025 活跃维护）

- **仓库地址**: https://github.com/kinguser981/TWRP-Recovery-Builder-2024
- **分支**: TWRP
- **Workflow 文件**: `.github/workflows/TWRP-Recovery-Builder.yml`
- **特点**:
  - **已升级到 `ubuntu-22.04`**（2025-05-06 更新）
  - 支持 twrp-14.1 / twrp-12.1 / twrp-11 / twrp-9.0
  - 智能检测 `twrp_` vs `omni_` 前缀的 makefile
  - 支持 boot / recovery / vendorboot 三种构建目标
  - 包含 LDCheck 依赖检查工具
  - 支持 Samsung 设备的 recovery.tar 格式
  - 包含 recovery installer zip

### 1.3 XcfyX/Action-TWRP-builder（azwhikaru 的 fork）

- **仓库地址**: https://github.com/XcfyX/Action-TWRP-builder
- **特点**: 在原版基础上做了一些优化和中文文档

---

## 2. Manifest 选择与初始化

### 2.1 AOSP Manifest vs Omni Manifest

| Manifest 仓库 | 适用分支 | Lunch 前缀 |
|---|---|---|
| `minimal-manifest-twrp/platform_manifest_twrp_aosp` | twrp-11, twrp-12.1, twrp-14, twrp-14.1 | `twrp_` |
| `minimal-manifest-twrp/platform_manifest_twrp_omni` | twrp-6.0, twrp-8.1, twrp-9.0 | `omni_` |

**关键结论**: 使用 `platform_manifest_twrp_aosp` 的 `twrp-12.1` 分支时，**必须使用 `twrp_` 前缀**，不是 `omni_`。

### 2.2 初始化命令

```bash
# 浅克隆初始化（推荐，节省磁盘空间）
repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1

# 同步源码
repo sync -j$(nproc --all) --force-sync
```

---

## 3. Lunch 目标：twrp_ vs omni_

### 3.1 正确的 Lunch 命令

在 `platform_manifest_twrp_aosp` 的 `twrp-12.1` 分支下：

```bash
# 正确 ✅ - AOSP manifest 使用 twrp_ 前缀
. build/envsetup.sh
lunch twrp_<device>-eng

# 错误 ❌ - omni_ 前缀仅适用于 omni manifest
lunch omni_<device>-eng
```

### 3.2 Makefile 命名要求

设备树中的产品 makefile 必须命名为 `twrp_<device>.mk`（而非 `omni_<device>.mk`）。

### 3.3 kinguser981 仓库的智能检测逻辑

```bash
# 优先查找 twrp_ 前缀，其次查找 omni_ 前缀
if [ -f ${DEVICE_PATH}/twrp_${DEVICE_NAME}.mk ]; then
    echo "DEVICE_MAKEFILE=twrp_${DEVICE_NAME}" >> $GITHUB_ENV
elif [ -f ${DEVICE_PATH}/omni_${DEVICE_NAME}.mk ]; then
    echo "DEVICE_MAKEFILE=omni_${DEVICE_NAME}" >> $GITHUB_ENV
else
    echo "No recovery makefile file found!"
fi
```

### 3.4 azwhikaru/XcfyX 仓库的前缀判断逻辑

```yaml
# 使用 haya14busa/action-cond@v1 条件判断
- name: Check Build Tree
  uses: haya14busa/action-cond@v1
  id: buildtree
  with:
    cond: ${{ github.event.inputs.MANIFEST_BRANCH == 'twrp-11' || github.event.inputs.MANIFEST_BRANCH == 'twrp-12.1' }}
    if_true: twrp
    if_false: omni
```

> **注意**: 此逻辑只覆盖了 twrp-11 和 twrp-12.1。如果使用 twrp-14 或 twrp-14.1 分支，需要手动添加到条件中。kinguser981 的仓库已修复此问题。

### 3.5 vendorsetup.sh 的内容

在 minimal-manifest-twrp AOSP 构建中，`vendorsetup.sh` 通常只包含一行：

```bash
export ALLOW_MISSING_DEPENDENCIES=true
```

某些旧设备树可能包含 `add_lunch_combo` 命令，但在 twrp-12.1 AOSP manifest 下通常不需要。

---

## 4. 构建目标名称

### 4.1 三种构建目标

| 构建目标 | Make 命令 | 产出文件 | 适用场景 |
|---|---|---|---|
| **recovery** | `make recoveryimage` | `recovery.img` | 有独立 Recovery 分区的设备 |
| **boot** | `make bootimage` | `boot.img` | Recovery 在 boot ramdisk 中（A/B 设备，boot header version ≤ 3） |
| **vendorboot** | `make vendorbootimage` | `vendor_boot.img` | Recovery 在 vendor_boot ramdisk 中（A/B 设备，boot header version ≥ 3） |

### 4.2 Workflow 中的构建命令

```bash
# 核心构建步骤
source build/envsetup.sh
export ALLOW_MISSING_DEPENDENCIES=true
lunch twrp_<device>-eng
make clean
make <BUILD_TARGET>image -j$(nproc --all)
# BUILD_TARGET 为 recovery / boot / vendorboot
# 最终 make 目标为 recoveryimage / bootimage / vendorbootimage
```

### 4.3 产物路径

```
out/target/product/<device>/recovery.img
out/target/product/<device>/boot.img
out/target/product/<device>/vendor_boot.img
```

---

## 5. vendorsetup.sh 导致 "pop_var_context" 错误的解决方案

### 5.1 错误现象

```
bash: pop_var_context: head of shell_variables not a function context
```

### 5.2 根本原因

这是一个 **Bash 5.x 的已知 bug**（从 Bash 5.2 开始被正式报告），在以下条件同时满足时触发：

1. **Bash 版本 5.1+**（Ubuntu 22.04 默认安装 Bash 5.1）
2. 脚本中使用了 `set -e`（errexit 模式）
3. 在函数内部使用 `eval` 执行了会失败的代码
4. 或者：脚本在 `source` 执行过程中发生了某种错误/异常退出

**关键发现**: 根据 GNU bug-bash 邮件列表的报告（2022-10-11，Xavier Delaruelle）和 NixOS 社区的分析：

> **`pop_var_context` 错误本身是误导性信息**。它不是真正的构建失败原因，而是**其他构建错误的连锁反应**。当构建过程中某个步骤失败时，Bash 在清理变量上下文时输出了这个内部调试信息。

### 5.3 在 TWRP 构建中的触发场景

在 TWRP/Android 构建中，`vendorsetup.sh` 被 `build/envsetup.sh` 自动 source 执行。如果 `vendorsetup.sh` 中包含有语法问题、引用了不存在的变量/函数，或在 `set -e` 模式下执行了返回非零状态的命令，就可能触发此错误。

**常见触发原因**:
- `vendorsetup.sh` 中使用 `add_lunch_combo`（在某些 AOSP manifest 版本中此函数可能不存在或行为不同）
- `vendorsetup.sh` 中的命令在当前 bash 环境中执行失败
- Bash 5.1/5.2 对变量作用域的处理与 Bash 4.x 不同

### 5.4 解决方案

#### 方案 A（推荐）: 简化或清空 vendorsetup.sh

在 twrp-12.1 AOSP manifest 下，`vendorsetup.sh` 通常不需要复杂内容。将其简化为：

```bash
# vendorsetup.sh
export ALLOW_MISSING_DEPENDENCIES=true
```

移除任何 `add_lunch_combo` 调用（lunch 目标在 twrp-12.1 下通过 makefile 自动注册）。

#### 方案 B: 在 Workflow 中直接设置环境变量，跳过 vendorsetup.sh

```bash
# 在 workflow 的构建步骤中直接设置
export ALLOW_MISSING_DEPENDENCIES=true
source build/envsetup.sh
# 不依赖 vendorsetup.sh，直接 lunch
lunch twrp_<device>-eng
```

#### 方案 C: 降级 Bash 到 4.x（不推荐，但在极端情况下可用）

```bash
# 在 GitHub Actions 步骤中
sudo apt-get install -y bash  # 如果有 bash 4.x 的 deb 包
# 或从源码编译 bash 4.4
```

> **注意**: 降级 Bash 在 GitHub Actions 环境中风险较高，可能影响其他工具。建议优先使用方案 A 或 B。

#### 方案 D: 检查真正的构建错误

由于 `pop_var_context` 是误导性错误，应该：
1. 在 workflow 中添加 `set +e` 或移除 `set -e` 以避免 errexit 模式
2. 查看完整的构建日志，找到在 `pop_var_context` 之前的真正错误
3. 修复真正的构建错误后，`pop_var_context` 错误会自动消失

---

## 6. 完整的 GitHub Actions Workflow 最佳实践

### 6.1 推荐 Workflow 结构（基于 kinguser981/TWRP-Recovery-Builder-2024）

```yaml
name: TWRP Recovery Builder

on:
  workflow_dispatch:
    inputs:
      MANIFEST_BRANCH:
        description: 'TWRP Minimal-Manifest Branch'
        required: true
        type: choice
        options:
          - twrp-12.1
          - twrp-11
      DEVICE_TREE_URL:
        description: 'Device Tree URL'
        required: true
        default: 'https://github.com/TeamWin/android_device_xxx'
      DEVICE_TREE_BRANCH:
        description: 'Device Tree Branch'
        required: true
        default: 'android-12.1'
      DEVICE_PATH:
        description: 'Device Path'
        required: true
        default: 'device/xxx/codename'
      DEVICE_NAME:
        description: 'Device Name'
        required: true
        default: 'codename'
      BUILD_TARGET:
        description: 'Build Target (boot/recovery/vendorboot)'
        required: true
        default: 'recovery'

jobs:
  build:
    name: Build TWRP by ${{ github.actor }}
    runs-on: ubuntu-22.04
    if: github.event.repository.owner.id == github.event.sender.id
    env:
      GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
    permissions:
      contents: write

    steps:
      # 1. 检出代码
      - name: Check Out
        uses: actions/checkout@v3

      # 2. 清理磁盘空间（关键！GitHub Actions 默认磁盘空间不足以编译 Android）
      - name: Cleanup
        uses: rokibhasansagar/slimhub_actions@main

      # 3. 设置交换空间
      - name: Set Swap Space
        uses: pierotofy/set-swap-space@master
        with:
          swap-size-gb: 24

      # 4. 安装构建依赖
      - name: Prepare Environment
        run: |
          sudo apt update
          sudo apt -y upgrade
          sudo apt -y install gperf gcc-multilib gcc-10-multilib g++-multilib g++-10-multilib \
            lib32ncurses5-dev x11proto-core-dev lib32z-dev libgl1-mesa-dev libxml2-utils \
            xsltproc bc ccache lib32readline-dev lib32z1-dev liblz4-tool libncurses5-dev \
            libsdl1.2-dev libwxgtk3.0-gtk3-dev lzop pngcrush schedtool squashfs-tools \
            imagemagick libbz2-dev lzma ncftp qemu-user-static libstdc++-10-dev libtinfo5 libgflags-dev
          sudo add-apt-repository universe
          sudo apt -y install libncurses5

      # 5. 安装 JDK 8
      - name: Install OpenJDK
        uses: actions/setup-java@v4
        with:
          distribution: zulu
          java-version: 8

      # 6. 安装 repo 工具
      - name: Install Repo
        run: |
          mkdir ~/bin
          curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo
          chmod a+x ~/bin/repo
          sudo ln -sf ~/bin/repo /usr/bin/repo

      # 7. 初始化 repo
      - name: Initialize Repo
        run: |
          mkdir workspace
          cd workspace
          git config --global user.name "TWRP Builder"
          git config --global user.email "builder@twrp.local"
          repo init --depth=1 \
            -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git \
            -b ${{ github.event.inputs.MANIFEST_BRANCH }}

      # 8. 同步源码
      - name: Repo Sync
        run: |
          cd workspace
          repo sync -j$(nproc --all) --force-sync

      # 9. 克隆设备树
      - name: Clone Device Tree
        run: |
          cd workspace
          git clone ${{ github.event.inputs.DEVICE_TREE_URL }} \
            -b ${{ github.event.inputs.DEVICE_TREE_BRANCH }} \
            ./${{ github.event.inputs.DEVICE_PATH }}

      # 10. 检测 makefile 前缀 (twrp_ vs omni_)
      - name: Check Build Makefile
        run: |
          cd workspace
          if [ -f ${{ github.event.inputs.DEVICE_PATH }}/twrp_${{ github.event.inputs.DEVICE_NAME }}.mk ]; then
            echo "DEVICE_MAKEFILE=twrp_${{ github.event.inputs.DEVICE_NAME }}" >> $GITHUB_ENV
          elif [ -f ${{ github.event.inputs.DEVICE_PATH }}/omni_${{ github.event.inputs.DEVICE_NAME }}.mk ]; then
            echo "DEVICE_MAKEFILE=omni_${{ github.event.inputs.DEVICE_NAME }}" >> $GITHUB_ENV
          else
            echo "No recovery makefile found!"
            exit 1
          fi

      # 11. 核心构建步骤
      - name: Build Recovery
        run: |
          cd workspace
          source build/envsetup.sh
          export ALLOW_MISSING_DEPENDENCIES=true
          lunch ${{ env.DEVICE_MAKEFILE }}-eng
          make clean
          make ${{ github.event.inputs.BUILD_TARGET }}image -j$(nproc --all)

      # 12. 上传到 Release
      - name: Upload to Release
        uses: softprops/action-gh-release@v1
        with:
          files: |
            workspace/out/target/product/${{ github.event.inputs.DEVICE_NAME }}/*.img
          name: TWRP for ${{ github.event.inputs.DEVICE_NAME }}
          tag_name: ${{ github.run_id }}
```

### 6.2 关键注意事项

1. **磁盘空间**: GitHub Actions runner 只有 ~14GB 可用空间，必须使用 `slimhub_actions` 清理
2. **交换空间**: 设置 24GB swap 防止 OOM
3. **JDK 版本**: twrp-12.1 使用 JDK 8（Zulu 发行版）
4. **Python**: twrp-12.1 和 twrp-11 不需要 Python 2（AOSP 已迁移到 Python 3）
5. **浅克隆**: `repo init --depth=1` 大幅减少下载量和磁盘占用
6. **ALLOW_MISSING_DEPENDENCIES**: 必须设置为 true，因为 minimal manifest 不包含完整 AOSP 源码

---

## 7. TeamWin 官方设备树示例

### 7.1 TeamWin/android_device_motorola_fogos（Android 12.1）

- **仓库**: https://github.com/TeamWin/android_device_motorola_fogos
- **分支**: android-12.1
- **构建命令**: `. build/envsetup.sh; lunch twrp_fogos-eng; make bootimage adbd -j$(nproc --all)`
- **vendorsetup.sh 内容**: `export ALLOW_MISSING_DEPENDENCIES=true`（仅一行）
- **产品 makefile**: `twrp_fogos.mk`
- **构建目标**: `bootimage`（该设备 recovery 在 boot 中）

### 7.2 设备树文件结构

```
android_device_motorola_fogos/
├── Android.bp
├── Android.mk
├── AndroidProducts.mk        # 引用 twrp_fogos.mk
├── BoardConfig.mk            # 板级配置
├── device.mk                 # 设备模块配置
├── recovery.fstab            # Recovery 分区表
├── system.prop
├── twrp_fogos.mk             # TWRP 产品 Makefile
├── vendor.prop
├── vendorsetup.sh            # export ALLOW_MISSING_DEPENDENCIES=true
├── bootctrl/
├── gpt-utils/
├── prebuilt/
└── recovery/root/
```

---

## 8. 依赖管理

### 8.1 .dependencies 文件

某些设备树包含 `twrp.dependencies` 或 `omni.dependencies` 文件，列出额外需要的仓库。`convert.sh` 脚本将其转换为 `.repo/local_manifests/roomservice.xml`。

### 8.2 local_manifests.xml 方式（推荐）

更现代的方式是直接在 `.repo/local_manifests/` 下创建 XML 文件：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <remote name="github" fetch="https://github.com/" />
  <project path="device/motorola/fogos"
    name="TeamWin/android_device_motorola_fogos"
    remote="github" revision="android-12.1" />
</manifest>
```

---

## 9. 来源清单

| 来源 | URL | 置信度 |
|---|---|---|
| minimal-manifest-twrp AOSP README | https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp | High |
| TWRP 官方编译指南 | https://twrp.me/faq/howtocompiletwrp.html | High |
| Uotan Wiki TWRP 编译教程 | https://wiki.uotan.cn/index.php?title=如何从源码构建_TWRP_Recovery | High |
| azwhikaru/Action-TWRP-Builder | https://github.com/azwhikaru/Action-TWRP-Builder | High |
| kinguser981/TWRP-Recovery-Builder-2024 | https://github.com/kinguser981/TWRP-Recovery-Builder-2024 | High |
| XcfyX/Action-TWRP-builder | https://github.com/XcfyX/Action-TWRP-builder | High |
| TeamWin/android_device_motorola_fogos | https://github.com/TeamWin/android_device_motorola_fogos | High |
| GNU bug-bash 邮件列表 pop_var_context 报告 | https://www.mail-archive.com/bug-bash@gnu.org/msg28815.html | High |
| NixOS 论坛 pop_var_context 分析 | https://discourse.nixos.org/t/bash-pop-var-context-head-of-shell-variables-not-a-function-context/26324 | Med |
| GitHub Issues: pop_var_context 错误模式 | 多个 GitHub Issues（faker2, BiliBiliToolPro, cylc-flow, mojo-nix 等） | Med |

---

## 10. 假设

1. 假设用户使用 `platform_manifest_twrp_aosp` 的 `twrp-12.1` 分支（而非 omni manifest）
2. 假设 `pop_var_context` 错误是在 `source build/envsetup.sh` 过程中触发的（vendorsetup.sh 被 envsetup.sh 自动 source）
3. 假设 GitHub Actions runner 的 Bash 版本为 5.1（Ubuntu 22.04 默认）
4. 假设设备树已正确配置 `twrp_<device>.mk` 和 `AndroidProducts.mk`

---

## 11. 风险与建议

1. **Bash 版本风险**: Ubuntu 22.04 的 Bash 5.1 可能与某些旧版 Android 构建脚本不兼容。如果遇到 `pop_var_context` 错误，首先检查是否有真正的构建错误被掩盖。
2. **磁盘空间风险**: GitHub Actions runner 磁盘空间有限（~14GB），即使使用 `slimhub_actions` 清理后也可能不够。建议使用 `--depth=1` 浅克隆。
3. **Workflow 时限**: GitHub Actions 单 job 最长运行 6 小时。TWRP 编译可能接近此限制，特别是首次编译。建议使用 ccache 加速。
4. **manifest 分支覆盖**: azwhikaru 原始仓库的 `Check Build Tree` 步骤只覆盖 twrp-11 和 twrp-12.1。使用其他分支时需要修改条件判断，或使用 kinguser981 的仓库。
5. **版本漂移**: TWRP 和 minimal-manifest-twrp 仓库会持续更新。建议在 workflow 中固定到特定 commit 而非分支 HEAD。
