# 开发工作流

> 本地 CI 为主，GitHub 只做最终把关。2026-12-08。

---

## 一句话说清

**日常在本地跑 CI（5 秒、免费、能拦住），完成后一次性 push，PR 时云端再验证一遍。**

---

## 1. 为什么这样设计

| 问题 | 本地 hook 的解法 |
|---|---|
| GitHub Actions 排队 3-8 分钟 | 本地 5 秒出结果 |
| macOS runner 计费 10 倍，额度有限 | 本地零成本 |
| Actions 只能事后报错，代码已经推上去了 | **本地能直接阻止 push** |
| 每次调试都跑云端，浪费额度 | 只在最后 PR 时跑一次 |

---

## 2. 日常工作流

### 2.1 写代码

```bash
# 在功能分支上开发
git checkout -b feature/glass-ui
```

### 2.1.1 带占位符的文案一律传 String（2026-12-14 事故）

**规矩：`L10n.text(key, [...])` 里凡是 `%@` 占位符，传进去的参数必须是 `String`，不能传 `Int`。**

反例（会崩）：

```swift
Text(L10n.text("home.card.inProgressCount", [count]))        // count 是 Int → SIGSEGV
```

正例：

```swift
Text(L10n.text("home.card.inProgressCount", [String(count)]))
```

**为什么会崩**：`[CVarArg]` 收到 `Int` 时，`String(format:)` 按 `%@` 把它当**对象指针**去解析，随后调用 `objc_opt_respondsToSelector`——在 `ImageRenderer` 的离屏渲染里直接 SIGSEGV，不是可捕获的异常。单元测试可以全绿，只有跑快照渲染或真机时才炸，所以很容易漏到合入之后。

**怎么发现**：新增带 `%@` 的 key 时，在快照测试或页面渲染路径里覆盖一次；`gate.sh` 与普通单测都拦不住这一类。

### 2.2 随时自检（不用等到 push）

```bash
cd mobile_app && ./scripts/pre-push-gate.sh
```

四步检查，约 5 秒：

```
▶ 1/4 静态门禁（9 条规则）
▶ 2/4 编译
▶ 3/4 测试（136 个）
▶ 4/4 测试数量断言（防 0 tests 假通过）
```

**不合格会明确告诉你哪里错了。**

### 2.3 提交

```bash
git add -A
git commit -m "feat: 完成玻璃 UI"
```

commit 不受限制，本地随便提。

### 2.4 Push（hook 自动拦截）

```bash
git push
```

`pre-push` hook 会自动再跑一遍 CI：

- **通过** → 推上去
- **失败** → 阻止 push，显示错误

```
╔══════════════════════════════════════╗
║  ✗ CI 未通过，push 被阻止             ║
║                                       ║
║  修复后重试。紧急情况可跳过：          ║
║    git push --no-verify                ║
╚══════════════════════════════════════╝
```

### 2.5 申请合并

```bash
gh pr create --title "玻璃 UI 重做" --body "..."
```

**这时 GitHub Actions 才第一次跑**（只在 `pull_request` 触发）。

三道门禁并行：

| Job | 平台 | 耗时 | 成本 |
|---|---|---|---|
| 文档完整性 | ubuntu | ~5s | 1x |
| 代码门禁 | ubuntu | ~5s | 1x |
| 编译与测试 | macOS | ~3min | 10x |
| 汇总 | ubuntu | ~2s | 1x |

总成本约 **33 分钟额度**（macOS 3 分钟 × 10 + 其他 12 秒 × 1）。

### 2.6 合并

CI 全绿 → 合并到 main。

---

## 3. 本地 CI 检查什么

### 3.1 静态门禁（9 条规则）

| 编号 | 检查 | 为什么 |
|---|---|---|
| G-01 | 禁 `as!` / `try!` / `unsafeBitCast` | 绕过编译器，崩溃在运行时才暴露 |
| G-02 | 禁 `"MATCHED"` / `"COMPLETED"` 字面量 | 已废弃的状态词 |
| G-03 | Domain 层外的裸状态字符串 | 拼错静默失败 |
| G-04 | 硬编码匹配权重 | 应可配置 |
| G-05 | 裸判 `statusCode == 409` | 应走 ErrorMapper |
| G-06 | Draft 类型里的身份字段 | 越权漏洞 |
| G-07 | `Distance(meters: 0)` | 用 0 代表失败 |
| G-08 | 源文件无对应测试 | 测试硬门禁 |
| G-09 | `XCTAssertTrue(true)` 空断言 | 形式测试 |

### 3.2 编译

`swift build` 必须通过。

### 3.3 测试

136 个测试必须全绿。

### 3.4 数量断言（这条很关键）

```bash
COUNT=$(grep -c "Test Case.*passed" /tmp/test-out.txt)
[ "$COUNT" -ge 100 ] || exit 1
```

**为什么需要这条**：曾经出过 `AppColor` 深色分支失效的 bug，导致深色快照全部渲染成浅色——**测试跑了、通过了、但什么也没验证**。数量断言能拦住「测试没真正跑起来」的情况。

---

## 4. 本地 hook 的安装

git hook **不会随 clone 自动带过去**，新成员要手动装：

```bash
cd <repo>
cp mobile_app/scripts/pre-push-gate.sh /tmp/g.sh 2>/dev/null || true

cat > .git/hooks/pre-push <<'HOOK'
#!/bin/bash
./mobile_app/scripts/pre-push-gate.sh || exit 1
HOOK
chmod +x .git/hooks/pre-push
```

或者更简单——我把安装脚本也放进仓库，clone 后跑一次：

```bash
./scripts/install-hooks.sh
```

---

## 5. 成本估算

| 场景 | 消耗 |
|---|---|
| 一次完整 PR CI | ~33 分钟额度 |
| 免费额度（2000 分钟，macOS 折算） | ~60 次 PR |
| 课程项目预估 | 10-20 次 PR |

**结论：够用两倍以上。**

如果不装本地 hook、每次都 push 触发 CI：
- 每次调试 5 分钟 × 10x = 50 分钟
- 2000 分钟 ÷ 50 = 40 次
- 实际开发中可能调试上百次 → **早早用完**

---

## 6. 紧急情况

```bash
# 跳过 hook（会记录，慎用）
git push --no-verify
```

**什么时候可以用**：
- 只改了文档一个错别字
- 紧急修复线上问题

**什么时候不能**：
- 改了代码逻辑
- 新增了功能

---

## 7. 故障排查

### hook 没触发

```bash
ls -la .git/hooks/pre-push    # 检查是否存在且可执行
chmod +x .git/hooks/pre-push  # 补可执行权限
```

### 本地通过但云端失败

可能原因：
1. 云端是干净环境（无本地缓存），某些隐式依赖没暴露
2. Xcode 版本不同
3. 平台差异（本地 macOS 26 vs 云端 macOS 14）

看 Actions 日志的 `swift --version` 对比。

### 测试数量断言误报

如果确实新增了测试导致数量变化，断言阈值（100）不需要改；如果是拆分了测试文件导致数量减少到 100 以下，说明有测试丢失，要么补回来要么改阈值并说明理由。
