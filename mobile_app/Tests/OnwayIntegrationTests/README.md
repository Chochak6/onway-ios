# Integration Tests

用户硬规则（W28）：**涉及交互的功能必须有 Integration Test。**

## 什么是 Integration Test（本项目定义）

如果测试需要 **2 个以上类型/层协作**才能跑通，就是 Integration Test。

| 不是 Integration | 是 Integration |
|---|---|
| 测 `OrderStateMachine.isLegal()` 返回值 | 测「接受任务 → 409 → 刷新不重试」全链路 |
| 测 `FormState.applyValidationErrors` 保留值 | 测「登录失败 400 → 表单值保留 → 用户改字段 → 可重提」 |
| 测候选卡 96% 渲染 | 测「创建请求 → 匹配 → 候选卡出现 → 点 Request → 状态变化」 |

## 必测场景

见 `.team/wiki/test-matrix.md` 的 IT-01 ~ IT-10，至少 10 个。

## 命名约定

`IT<n>_<场景描述>Tests.swift`，用例名对应场景编号：

```swift
final class IT01_LoginFlowTests: XCTestCase {
    func testLoginSuccessSavesTokenAndSubsequentRequestsCarryIt() async { }
}
```

## 跑法

```bash
cd mobile_app && swift test --disable-sandbox --filter OnwayIntegrationTests
```
