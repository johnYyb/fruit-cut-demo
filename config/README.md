# 果园快切配置

修改 JSON 后重新启动游戏。存档以关卡号和刀光 ID 记录进度，发布后请在数组末尾追加，不要重新编号。选关每页显示 20 关，商店每页显示 4 款刀光。

## 新增关卡

在 [levels.json](levels.json) 最后一项后加逗号，再加入新关卡，例如：

```json
{"level": 51, "duration": 56, "spawn_interval": 0.665, "flight": 1.36, "waves": [1,2,1,3], "bomb_interval": 4, "rare_probability": 0.1, "max_misses": 3}
```

- `level` 从 1 连续递增。`duration` 为关卡秒数，`spawn_interval` 为每波间隔（至少 0.1 秒），`flight` 为最长飞行秒数。
- `waves` 循环指定每波普通水果数。示例依次抛出 1、2、1、3 个，再从 1 个开始。
- `bomb_interval` 为每隔多少波额外出现炸弹，0 表示关闭。`rare_probability` 是每波额外出现一颗稀有水果的概率，取值 0 到 1。
- 累计失误达到 `max_misses` 立即失败。通关时从 3 星起每次失误减 1 星，最低 1 星。

## 新增水果

将正方形透明背景图片放进 [art](../art/)，在 [fruits.json](fruits.json) 中追加一项。示例需要先提供对应图片：

```json
{"name": "荔枝", "texture": "res://art/lychee.svg", "juice": "#ffe4df", "score": 10}
```

普通水果等概率出现，`seeds` 控制切面是否有籽，`miss_penalty` 控制落地是否计失误。新增派对水果可复制金苹果配置，`duration` 为派对秒数，多种派对水果共用关卡的稀有概率。炸弹只保留一项。

## 新增刀光

在 [blades.json](blades.json) 追加一项，`id` 从 0 连续递增，初始刀光免费。`style` 可复用 `plain`、`blossom`、`flame`、`rainbow`。全新绘制方式或水果机制仍需在 [playfield.gd](../playfield.gd) 实现。

```json
{"id": 4, "name": "海风", "price": 150, "style": "plain", "color": "#2299ff"}
```
