# T889 G-16 玻璃壳结构判定 —— 验证证据（自动汇总）

## 1. 主干 wt-T889（改后 gate）
```
$ cd mobile_app && bash scripts/gate.sh
  ✓ 卡面分支前缀校验通过

✓ 全部门禁通过
```

## 2. 六个下游 worktree：原 gate（before）→ 换新 gate（after）→ 还原原 gate
```
--- wt-T861 ---
[before|原 gate] ✗ 以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）： SendParcelView(0张) SendReviewView(0张) SendTimeView(0张)
[after|新 gate]  ✓ 全部门禁通过
--- wt-T862 ---
[before|原 gate] ✗ 以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）： CandidateDetailView(0张) MatchesView(0张)
[after|新 gate]  ✓ 全部门禁通过
--- wt-T864 ---
[before|原 gate] 
[after|新 gate]  ✓ 全部门禁通过
--- wt-T866 ---
[before|原 gate] 
[after|新 gate]  ✓ 全部门禁通过
--- wt-T859 ---
[before|原 gate] ✗ 以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）： A1WelcomeView(0张) LoginView(0张) RegisterView(0张)
[after|新 gate]  ✓ 全部门禁通过
--- wt-T860 ---
[before|原 gate] ✗ 以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）： SendPlaceView(0张)
[after|新 gate]  ✓ 全部门禁通过
```

## 3. 反例夹具（临时注入 wt-T889 Sources/OnwayUI/G16GlassShellProbe.swift 后跑 gate，已 trash 清理）
```
$ bash scripts/gate.sh  → exit=1
✗ 以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）： ProbeDirectNoHeaderView(0张) ProbeExtraVisualView(0张) ProbeFakeNameGlassScreen(0张) ProbeHollowShellView(0张) ProbeMissingDelegateView(0张) ProbePlainView(0张) ProbeRealContent(0张)

应豁免且未出现在上列 MISSING 的：ProbeWrappedGoodView(包装 *GlassScreen)、ProbeDirectGlassView(AppGlassCanvas+ScrollView+AppGlassPageHeader 直写)
仍报缺基线的反例：ProbeFakeNameGlassScreen(名字像 GlassScreen 但 body 画 Text)、ProbeHollowShellView(假壳定义体自画 Text)、ProbeExtraVisualView(壳外多画 VStack+Text)、ProbeMissingDelegateView(委托 ProbeMissingContent 不存在)、ProbeDirectNoHeaderView(只有 Canvas+ScrollView 没 PageHeader)、ProbePlainView(普通 Text 页面)、ProbeRealContent(普通内容视图)
```

## 4. T859/T860/T862/T864/T866 新壳形状覆盖
- T861 SendGlassScreen 包装（3 页：SendParcelView/SendTimeView/SendReviewView）→ 覆盖
- T866 CarryAvailableGlassScreen / OrderProgressGlassScreen / TaskDetailGlassScreen 包装（3 页）→ 覆盖
- T859 AuthGlassScreen 包装（A1WelcomeView/LoginView/RegisterView）→ 覆盖（before 报 3 页缺基线，after 全部门禁通过）
- T862 MatchesView / CandidateDetailView 直写玻璃壳 → 覆盖（before 报 MatchesView/CandidateDetailView 缺基线，after 通过）
- T864 CarryOrderStep1View 直写玻璃壳 → 覆盖（after 通过；before 在该 worktree 全过说明其尚未暴露/或已另有基线）
- T860 SendPlaceView 直写玻璃壳 → 覆盖（before 报 SendPlaceView 缺基线，after 通过）
