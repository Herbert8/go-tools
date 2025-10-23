#!/bin/bash

# 工程结构参考
# https://github.com/golang-standards/project-layout/blob/master/README.md
# https://zhuanlan.zhihu.com/p/346573562
# https://www.cnblogs.com/codexiaoyi/p/14961852.html
# https://github.com/go-kratos/kratos/blob/main/README_zh.md

set -eu

# ---------- 颜色与提示函数 ----------
GREEN='\033[1;32m'
CYAN='\033[1;36m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
BOLD='\033[1m'
NC='\033[0m' # reset

say()     { echo -e "${CYAN}$*${NC}"; }
warn()    { echo -e "${YELLOW}⚠ $*${NC}"; }
error()   { echo -e "${RED}✖ $*${NC}"; }
success() { echo -e "${GREEN}✔ $*${NC}"; }
step()    { echo -e "\n${BOLD}▶ $*${NC}"; }

trap 'error "出错：命令执行失败（行号: $LINENO）。"; exit 1' ERR

cat <<'ASCII'
 __^__                                                                            __^__
( ___ )--------------------------------------------------------------------------( ___ )
 | / | Standard Go Project Layout Reference:                                      | \ |
 | / |   https://github.com/golang-standards/project-layout/blob/master/README.md | \ |
 | / |   https://zhuanlan.zhihu.com/p/346573562                                   | \ |
 | / |   https://www.cnblogs.com/codexiaoyi/p/14961852.html                       | \ |
 |___|                                                                            |___|
(_____)--------------------------------------------------------------------------(_____)

ASCII

# ---------- 参数与环境 ----------
PROJECT_ROOT=${1:-.}

step "解析工程路径"
if [[ "${PROJECT_ROOT}" != "." ]]; then
  say "准备创建工程目录：${PROJECT_ROOT}"
  mkdir -p "$PROJECT_ROOT"
fi

PROJECT_ROOT=$(cd "$PROJECT_ROOT" && pwd)
say "工程根目录：${PROJECT_ROOT}"

# 依赖检测
step "检查依赖"
if ! command -v go >/dev/null 2>&1; then
  error "未检测到 Go，请先安装：https://go.dev/dl/"
  exit 1
fi
success "Go 已安装：$(go version)"

if command -v goreleaser >/dev/null 2>&1; then
  success "GoReleaser 已安装：$(goreleaser --version | head -n1)"
else
  warn "未检测到 GoReleaser，将跳过相关打包/构建（可选）：https://goreleaser.com/install/"
fi

if command -v just >/dev/null 2>&1; then
  success "just 已安装：$(just --version | head -n1)"
else
  warn "未检测到 just（可选任务编排工具）：https://github.com/casey/just#installation"
fi

# ---------- 基础目录 ----------
step "创建标准目录结构（已存在则跳过）"
mkdir -p "$PROJECT_ROOT" # 保底
for dir in \
  cmd/app internal pkg api web \
  configs init scripts build deployments test \
  docs tools examples third_party assets website
do
  mkdir -p "$PROJECT_ROOT/$dir"
  say "目录就绪：$dir"
done
success "目录结构创建完成"

# ---------- 辅助函数：安全写文件（存在则跳过/备份） ----------
create_or_keep() {
  local file="$1"
  local content="$2"
  if [[ -e "$file" ]]; then
    warn "已存在：${file}（保持不变）"
  else
    printf "%s" "$content" > "$file"
    success "已创建：$file"
  fi
}

backup_and_write() {
  local file="$1"
  local content="$2"
  if [[ -e "$file" ]]; then
    local bak="${file}.bak.$(date +%Y%m%d%H%M%S)"
    cp -f "$file" "$bak"
    warn "已备份旧文件：$bak"
  fi
  printf "%s" "$content" > "$file"
  success "已写入：$file"
}

# ---------- go mod init ----------
step "初始化 Go Module"
module_name=$(basename "$PROJECT_ROOT")
module_name=${module_name// /_}

if [[ -f "$PROJECT_ROOT/go.mod" ]]; then
  warn "检测到 go.mod，跳过 go mod init"
else
  (cd "$PROJECT_ROOT" && go mod init "$module_name")
  success "go mod init 完成：$module_name"
fi

# ---------- 生成 app.go ----------
step "生成示例应用：cmd/app/app.go"
APP_GO_CONTENT=$(cat <<'EOF'
package main

import (
	"fmt"
	"log"
	"log/slog"
	"os"
)

var (
	version   string
	buildTime string
)

func main() {
	fmt.Println("Create project successfully!")
	fmt.Printf("Version: %s\n", version)
	fmt.Printf("Build Time: %s\n", buildTime)
	log.Println("Test log.")
	slog.Debug("Show executable file location", "exe-path", os.Args[0])
}

func init() {
	// 设置日志格式，显示代码行号
	log.SetFlags(log.Lshortfile | log.LstdFlags)
	slog.SetLogLoggerLevel(slog.LevelDebug)
}
EOF
)
create_or_keep "$PROJECT_ROOT/cmd/app/app.go" "$APP_GO_CONTENT"

# ---------- 生成测试 ----------
step "生成测试样例：test/app_test.go"
APP_TEST_CONTENT=$(cat <<'EOF'
package test

import (
	"log"
	"os"
	"testing"
)

func setup() {
	log.Println("Before all tests ================>>")
}

func teardown() {
	log.Println("<<================= After all tests")
}

func TestApp(t *testing.T) {
	t.Log("Running tests.")
}

func TestMain(m *testing.M) {
	setup()
	code := m.Run()
	teardown()
	os.Exit(code)
}
EOF
)
create_or_keep "$PROJECT_ROOT/test/app_test.go" "$APP_TEST_CONTENT"

# ---------- 运行与测试 ----------
step "运行示例程序"
BUILD_TIME=$(date +'%Y-%m-%d %H:%M:%S %z' || date -u '+%Y-%m-%d %H:%M:%S +0000')
(
  cd "$PROJECT_ROOT"
  set +e
  go run -ldflags="-s -w -X 'main.version=0.0.1' -X 'main.buildTime=$BUILD_TIME'" ./cmd/app
  rc=$?
  set -e
  if [[ $rc -ne 0 ]]; then
    warn "运行失败（可能依赖缺失或代码未就绪），可稍后修复再执行。"
  else
    success "示例程序运行成功"
  fi
)

step "执行单元测试"
(
  cd "$PROJECT_ROOT"
  set +e
  go test -v ./test
  rc=$?
  set -e
  if [[ $rc -ne 0 ]]; then
    warn "测试失败（请根据输出修复），稍后可再次执行：go test -v ./test"
  else
    success "单元测试通过"
  fi
)

# ---------- 生成 .goreleaser.yaml ----------
step "生成 GoReleaser 配置（.goreleaser.yaml）"
GORELEASER_YAML=$(cat <<'EOF'
version: 2

before:
  hooks:
    - go mod tidy
    - go generate ./...

builds:
  - id: app
    main: ./cmd/app
    # binary: app
    env:
      - CGO_ENABLED=0
    goos:
      - linux
      - windows
      - darwin
    goarch:
      - amd64
      - arm64
    ldflags:
      - -s -w -X 'main.version={{.Version}}' -X 'main.buildTime={{.Date}}'

archives:
  - formats: [tar.gz]
    name_template: >-
      {{ .ProjectName }}_
      {{- title .Os }}_
      {{- if eq .Arch "amd64" }}x86_64
      {{- else if eq .Arch "386" }}i386
      {{- else }}{{ .Arch }}{{ end }}
      {{- if .Arm }}v{{ .Arm }}{{ end }}
    format_overrides:
      - goos: windows
        formats: [zip]

changelog:
  sort: asc
  filters:
    exclude:
      - "^docs:"
      - "^test:"

release:
  footer: >-

    ---

    Released by [GoReleaser](https://github.com/goreleaser/goreleaser).
EOF
)
create_or_keep "$PROJECT_ROOT/.goreleaser.yaml" "$GORELEASER_YAML"

# ---------- 试跑 GoReleaser ----------
if command -v goreleaser >/dev/null 2>&1; then
  step "使用 GoReleaser 本机单目标试构建（--snapshot --single-target）"
  (
    cd "$PROJECT_ROOT"
    set +e
    goreleaser build --clean --snapshot --single-target
    rc=$?
    set -e
    if [[ $rc -ne 0 ]]; then
      warn "GoReleaser 构建失败，可稍后修复配置或代码后运行：goreleaser build --clean --snapshot --single-target"
    else
      success "GoReleaser 本机构建完成，产物位于：dist/"
    fi
  )
else
  warn "跳过 GoReleaser 构建（未安装 goreleaser）"
fi

# ---------- 生成 justfile ----------
step "生成 justfile（命令编排）"
JUSTFILE_CONTENT=$(cat <<'EOF' | sed "s/<MODULE_NAME>/$module_name/g"
# Justfile（https://github.com/casey/just）
# Go 项目任务编排脚本

set shell := ["bash", "-cu"]
set dotenv-load := true

# ---------- 变量 ----------
project_name := `basename "$PWD"`
BINARY := env_var_or_default("BINARY", "app")
version := env_var_or_default("VERSION", `git describe --tags --dirty --always 2>/dev/null || echo "0.0.0-dev"`)
date := env_var_or_default("BUILD_TIME", `date -u '+%Y-%m-%d %H:%M:%S +0000'`)
ldflags := "-s -w -X 'main.version={{version}}' -X 'main.buildTime={{date}}'"

# 默认任务（help）
default: help

# 显示命令列表和功能说明
help:
	@just -l

# 运行项目（带版本和时间信息）
run:
	go run -ldflags="{{ldflags}}" ./cmd/app

# 构建可执行文件到 build/
build:
	mkdir -p build
	go build -ldflags "{{ldflags}}" -o build/<MODULE_NAME> ./cmd/app
	@echo "✅ 构建完成: bin/{{BINARY}}"

# 执行单元测试（含 race 检查）
test:
	go test -race -v ./...

# 代码格式化
fmt:
	go fmt ./...

# 静态分析（内置 vet）
vet:
	go vet ./...

# 使用 staticcheck 进行更深入的静态检查
lint:
	@if command -v staticcheck >/dev/null 2>&1; then \
		staticcheck ./... ; \
	else \
		echo "⚠️  staticcheck 未安装，跳过（安装见 https://staticcheck.io）"; \
	fi

# 整理 go.mod/go.sum
tidy:
	go mod tidy

# 执行 go generate
gen:
	go generate ./...

# 清理构建输出（bin/ dist/）
clean:
	rm -rf bin dist
	@echo "🧹 已清理: bin/ dist/"

# 一键执行 fmt、vet、lint、test
ci:
	@echo "🚀 Running CI checks..."
	just fmt vet lint test

# 使用 goreleaser 本地构建 当前系统 可执行文件
gr-build:
	@if command -v goreleaser >/dev/null 2>&1; then \
		goreleaser build --clean --snapshot --single-target ; \
	else \
		echo "⚠️ goreleaser 未安装，请参考 https://goreleaser.com/install/"; exit 1; \
	fi

# 使用 goreleaser 本地构建 多系统 可执行文件
gr-build-all:
	@if command -v goreleaser >/dev/null 2>&1; then \
		goreleaser build --clean --snapshot ; \
	else \
		echo "⚠️ goreleaser 未安装，请参考 https://goreleaser.com/install/"; exit 1; \
	fi

# 使用 goreleaser 打包多平台版本（不发布）
gr-snapshot:
	@if command -v goreleaser >/dev/null 2>&1; then \
		goreleaser release --snapshot --skip-publish --clean ; \
	else \
		echo "⚠️ goreleaser 未安装，请参考 https://goreleaser.com/install/"; exit 1; \
	fi

# 发布正式版本（需配置令牌）
gr-release:
	@if command -v goreleaser >/dev/null 2>&1; then \
		goreleaser release --clean ; \
	else \
		echo "⚠️ goreleaser 未安装，请参考 https://goreleaser.com/install/"; exit 1; \
	fi

# 打印当前变量值（调试用）
print-ldflags:
	@echo "{{ldflags}}"

# 查看编译注入的 ldflags
print-vars:
	@echo "project_name = {{project_name}}"
	@echo "BINARY       = {{BINARY}}"
	@echo "version      = {{version}}"
	@echo "date         = {{date}}"
EOF
)
create_or_keep "$PROJECT_ROOT/justfile" "$JUSTFILE_CONTENT"

# ---------- 结束提示与引导 ----------
step "总结与后续操作"
success "工程初始化完成：$PROJECT_ROOT"
say "常用命令："
echo "  - just（查看任务） / just run / just build"
echo "  - go run ./cmd/app"
echo "  - goreleaser build --clean --snapshot --single-target   # 如已安装"

# 自动试构建（可选）
(
  cd "$PROJECT_ROOT"
  if command -v just >/dev/null 2>&1; then
    step "尝试使用 just 进行一次本机构建"
    set +e
    if command -v goreleaser >/dev/null 2>&1; then
      just gr-build
    else
      just build
    fi
    rc=$?
    set -e
    if [[ $rc -ne 0 ]]; then
      warn "just 构建未成功，可稍后通过 'just build' 或 'go build ./cmd/app' 重试。"
    else
      success "just 构建完成"
    fi
  else
    warn "未安装 just，跳过自动构建。可手动执行：go build ./cmd/app"
  fi
)

success "全部步骤完成。祝开发顺利！"
