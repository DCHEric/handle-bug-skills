#!/bin/bash
# OIS Download Skill - 依赖检查脚本
# 自动检测并安装所需的 Python 依赖
# 兼容 uv, pip3, pip 等包管理工具

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 必需的依赖包（检测用）和安装规范（含版本约束）
REQUIRED_PACKAGES=("baidubce" "bce-python-sdk")
INSTALL_SPECS=("baidubce>=0.8.3" "bce-python-sdk>=0.9.68")
MIN_PYTHON_VERSION="3.12"

# 缺失的依赖包（全局数组，由 check_dependencies 填充）
MISSING_PACKAGES=()

# 打印带颜色的消息
print_info() { echo -e "${BLUE}ℹ${NC} $1"; }
print_success() { echo -e "${GREEN}✓${NC} $1"; }
print_warning() { echo -e "${YELLOW}⚠${NC} $1"; }
print_error() { echo -e "${RED}✗${NC} $1"; }

# 检查命令是否存在
command_exists() {
    command -v "$1" &> /dev/null
}

# 比较版本号
version_ge() {
    printf '%s\n%s' "$2" "$1" | sort -V -C
}

# 检查 Python 版本
check_python_version() {
    print_info "检查 Python 版本..."

    if ! command_exists python3; then
        print_error "未找到 Python 3"
        return 1
    fi

    PYTHON_VERSION=$(python3 --version 2>&1 | awk '{print $2}')
    print_info "检测到 Python ${PYTHON_VERSION}"

    if version_ge "$PYTHON_VERSION" "$MIN_PYTHON_VERSION"; then
        print_success "Python 版本满足要求 (>= ${MIN_PYTHON_VERSION})"
        return 0
    else
        print_error "Python 版本过低，需要 >= ${MIN_PYTHON_VERSION}"
        return 1
    fi
}

# 检测可用的包管理工具
detect_package_manager() {
    if command_exists uv; then
        echo "uv"
    elif command_exists pip3; then
        echo "pip3"
    elif command_exists pip; then
        echo "pip"
    else
        echo "none"
    fi
}

# 获取包对应的可导入模块名
get_import_name() {
    case "$1" in
        bce-python-sdk) echo "baidubce" ;;
        *) echo "${1//-/_}" ;;
    esac
}

# 检查单个包是否已安装
check_package() {
    local import_name
    import_name=$(get_import_name "$1")
    python3 -c "import importlib.util; exit(0 if importlib.util.find_spec('${import_name}') else 1)" 2>/dev/null
}

# 检查所有依赖包，结果写入全局 MISSING_PACKAGES 数组
check_dependencies() {
    print_info "检查依赖包..."

    MISSING_PACKAGES=()

    for package in "${REQUIRED_PACKAGES[@]}"; do
        if check_package "$package"; then
            print_success "${package} 已安装"
        else
            print_warning "${package} 未安装"
            MISSING_PACKAGES+=("$package")
        fi
    done
}

# 使用 uv 安装依赖
install_with_uv() {
    print_info "使用 uv 安装依赖..."

    if [ -f "pyproject.toml" ]; then
        print_info "检测到 pyproject.toml，使用 uv add..."
        uv add "${INSTALL_SPECS[@]}"
    else
        print_info "使用 uv pip install..."
        uv pip install "${INSTALL_SPECS[@]}"
    fi
}

# 使用 pip 安装依赖
install_with_pip() {
    local pip_cmd=$1
    print_info "使用 ${pip_cmd} 安装依赖..."
    $pip_cmd install "${INSTALL_SPECS[@]}"
}

# 主函数
main() {
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  OIS Download Skill - 依赖检查"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # 检查 Python 版本
    if ! check_python_version; then
        exit 1
    fi

    echo ""

    # 检查依赖
    check_dependencies
    echo ""

    # 如果所有依赖都已安装
    if [ ${#MISSING_PACKAGES[@]} -eq 0 ]; then
        print_success "所有依赖已安装完成！"
        echo ""
        print_info "你可以开始使用 OIS Download Skill:"
        echo "  • 在 Claude Code 中: /ois-download"
        echo "  • 或使用脚本: python .claude/skills/ois-download/generate_url.py '<json>'"
        echo ""
        exit 0
    fi

    # 有缺失的依赖
    print_warning "发现 ${#MISSING_PACKAGES[@]} 个缺失的依赖包"
    echo ""

    # 检测包管理工具
    PKG_MANAGER=$(detect_package_manager)

    if [ "$PKG_MANAGER" = "none" ]; then
        print_error "未找到可用的包管理工具 (uv/pip3/pip)"
        echo ""
        print_info "请先安装 pip 或 uv:"
        echo "  • pip: https://pip.pypa.io/en/stable/installation/"
        echo "  • uv: https://github.com/astral-sh/uv"
        exit 1
    fi

    print_info "检测到包管理工具: ${PKG_MANAGER}"
    echo ""

    case "$PKG_MANAGER" in
        uv)
            install_with_uv
            ;;
        pip3|pip)
            install_with_pip "$PKG_MANAGER"
            ;;
    esac

    echo ""
    print_success "依赖安装完成！"
    echo ""

    # 再次检查
    print_info "验证安装..."
    check_dependencies
    echo ""

    if [ ${#MISSING_PACKAGES[@]} -eq 0 ]; then
        print_success "验证通过，所有依赖已正确安装！"
    else
        print_error "部分依赖安装失败，请手动安装:"
        echo "  ${PKG_MANAGER} install ${INSTALL_SPECS[*]}"
        exit 1
    fi

    echo ""
    print_success "设置完成！"
    echo ""
}

# 运行主函数
main "$@"
