# 手把手：在 Coze 里建「virtual_tryon」工作流

> 你当前状态：已有一个工作流，画布上只有 **开始** 和 **结束**，中间还空。  
> 本教程按**最少可用路径**写：先跑通 **「入参 → 一张图/一段 JSON 出参」**，再慢慢加生图模型。  
> 扣子界面会随版本微调，**词义一致即可**；找不到同名按钮时，在同类菜单里找「节点 / 添加 / 插件 / 大模型 / 代码」。

---

## 开始前先准备什么

1. 浏览器登录 **https://www.coze.cn**（或你用的企业域名），进入**工作流**里打开 **virtual_tryon**。
2. 准备一个**简单测试 JSON**（先不用真实图，后面再换真 URL），先复制到记事本备用：

```json
{
  "schema_version": 1,
  "model_gender": "female",
  "items": [
    {
      "garment_id": "test-1",
      "name": "测试",
      "category": "衣服",
      "image_url": "https://via.placeholder.com/200.jpg"
    }
  ]
}
```

3. 心里要有两件事（避免迷路）：  
   - **开始** = 工作流**入口**（App 会把你传的参数传进来）。  
   - **结束** = 工作流**出口**（App 要读这里的返回）。

---

## 第一步：理清楚「开始」要接什么

目标：让工作流**知道** App 要传**一整段 JSON**（与 `docs/coze_virtual_tryon_workflow.md` 里 `payload` 对齐）。

1. 在画布上**点击**紫色的 **【开始】** 节点。  
2. 右侧或下方会出 **输入 / 变量 / 参数** 区域（各版本叫法略不同）。  
3. 把默认的 `input` 改成下面两种方式**选一种**（建议新手用 **A**）：

| 方式 | 做法 | 适合 |
|------|------|------|
| **A. 一个字符串，整包 JSON** | 删除多余变量，只留 **1 个** 输入，名字如 `payload`，类型选 **String / 字符串** | 和 App 里 `jsonEncode({ "payload": {...} })` 好对齐 |
| **B. 多字段** | 分别建 `model_gender`（字符串）、`items_json`（字符串）等 | 适合你想在界面上分栏调试 |

4. 若你删不掉默认变量，可保留 `input`，在下一步用 **代码** 把 `input` 当 `payload` 用即可。

> **保存**：有「保存 / 仅保存 / 云同步」时随手点一次，避免白做。

---

## 第二步：中间先放一个「读 JSON」的节点（推荐）

你多半拿到的是**字符串**里的 JSON，需要先变成「对象」才好后面写条件。下面把 **【开始】输入怎么设、代码节点输入/输出怎么设、代码贴什么** 写死，你按表操作即可。

### 2.1 【开始】节点：你要设成什么

| 项 | 建议值 |
|----|--------|
| 输入变量名 | **`payload`**（若你删不掉默认名，用 **`input`** 也可以，注意和下面代码参数名一致） |
| 类型 | **String / 字符串** |
| 试运行时填什么 | 见本文最上面「测试 JSON」，**整段复制成一行字符串**贴进 `payload`（不要带外面再包一层引号损坏结构；就是纯文本一个 JSON） |

App 真实请求时，会发类似：

`{"payload":{"schema_version":1,"model_gender":"female","items":[...]}}` **整段**作为字符串进 `payload`；下面代码**两种**都支持（带/不带外层 `payload` 键）。

---

### 2.2 【代码】节点：在 Coze 里要点什么

1. **添加入口**：从【开始】拖一条线到【代码】（或点代码节点配置「上游」为开始）。  
2. **输入绑定**（界面里通常叫「输入参数 / 引用上一步」）：

   - 若开始变量叫 **`payload`**：代码节点入参名建议设 **`payload`**，并**绑定** = 开始节点的 **`payload`**。  
   - 若开始只有 **`input`**：代码里用参数名 **`input`**，下方代码已用 **`payload_or_input`** 逻辑兼容（或把我方代码中的 `payload` 改成你的开始变量名）。

3. **输出声明**（在代码节点右侧「输出」里**逐个新增**，类型尽量一致，否则运行会报错）：

| 输出变量名 | 类型 | 含义 |
|------------|------|------|
| `parse_ok` | Boolean | 字符串能否被 `json.loads` 成功（仅语法层） |
| `input_valid` | Boolean | 业务是否合法：有 `items`、且**每一件**的 `image_url` 为**带域名的 https**（拒绝 `http://`、及仅 `https://` 等无效链，与 PRD「整单失败」一致） |
| `error_code` | String | 无错时 `""`；有错时如 `INVALID_JSON`、`INVALID_INPUT` |
| `error_message` | String | 给人看的短句，无错时 `""` |
| `model_gender` | String | 解析出的 `male` / `female`，失败时 `""` |
| `item_count` | Integer / Number | `items` 条数 |
| `first_image_url` | String | 第 0 件衣的 `image_url`，没有则 `""` |
| `items_json` | String | 整个 `items` 数组再 `json.dumps` 成**一行字符串**，给后面「生图」节点用 |

> 若你的 Coze **只能返回一个对象**而不让拆多输出：可只保留一个输出 `result`（String），值为整段 JSON 字符串，但后面节点不好用，**能拆成上表尽量拆**。

4. **粘贴代码**：见 **2.3**（Python）。若你的节点**只支持 JavaScript**，用 **2.4**。

5. **连线**：**开始 → 代码**（先不要接到结束，等你在「试运行」里看到每个输出都有值再接结束）。

---

### 2.3 可粘贴代码（Python 3，优先用这个）

**重要：扣子工作流里函数收到的不是裸字符串，而是 `Args` 对象。**  
若写 `def main(payload: str)` 并对 `payload` 做 `.strip()`，会报：

`Args' object has no attribute 'strip'`

正确写法是 **`async def main(args) -> dict:`**（扣子**新版沙箱**要求 `main` 为**协程**；若你那边仍报与 async 相关错误，可再改回 `def main` 二选一，见下 **2.3.2**），再用 **`args.入参名`** 取字符串。

把下面**整段**贴进代码节点，替换旧版。

```python
import json
from urllib.parse import urlparse


def _is_valid_https_image_url(url: str) -> bool:
    """必须是 https，且 URL 可解析出主机名（拒绝 http://、以及仅含 https:// 前缀的无效链）。"""
    u = (url or "").strip()
    if not u.startswith("https://"):
        return False
    try:
        p = urlparse(u)
    except Exception:
        return False
    if p.scheme != "https":
        return False
    if not (p.netloc and str(p.netloc).strip()):
        return False
    return True


async def main(args) -> dict:
    """
    从 Args 上取与「入参名」同名的属性（常见为 input 或 payload），再按 JSON 解析。
    支持两种形态：裸对象 或 外层 { "payload": { ... } }。
    另支持：Coze 试运行把一段 JSON 拆成多个入参时，用字段拼回。
    """
    p = _resolve_raw_payload_string(args)
    raw = p.strip()
    if not raw:
        return _out(False, False, "INVALID_JSON", "入参为空", "", 0, "", "[]")

    raw = _unwrap_outer_json_string(raw)

    try:
        root = json.loads(raw)
    except Exception as e:
        return _out(False, False, "INVALID_JSON", f"JSON 解析失败: {e}", "", 0, "", "[]")

    if not isinstance(root, dict):
        return _out(False, False, "INVALID_JSON", "根不是对象", "", 0, "", "[]")

    data = root.get("payload") if isinstance(root.get("payload"), dict) else root

    model_gender = (data.get("model_gender") or "").strip().lower()
    items = data.get("items")

    if not isinstance(items, list) or len(items) == 0:
        return _out(True, False, "INVALID_INPUT", "items 必须为非空数组", model_gender, 0, "", "[]")

    if model_gender not in ("male", "female"):
        return _out(True, False, "INVALID_INPUT", "model_gender 必须是 male 或 female", model_gender, len(items), "", json.dumps(items, ensure_ascii=False))

    ok_items = True
    first_url = ""
    for i, it in enumerate(items):
        if not isinstance(it, dict):
            ok_items = False
            break
        url = (it.get("image_url") or "").strip()
        if not _is_valid_https_image_url(url):
            ok_items = False
            break
        if i == 0:
            first_url = url

    if not ok_items:
        return _out(
            True,
            False,
            "INVALID_INPUT",
            "每件衣物的 image_url 须为含域名的 https 链接（禁止 http://、以及仅 https:// 前缀）",
            model_gender,
            len(items),
            first_url,
            json.dumps(items, ensure_ascii=False),
        )

    return _out(
        True,
        True,
        "",
        "",
        model_gender,
        len(items),
        first_url,
        json.dumps(items, ensure_ascii=False),
    )


def _resolve_raw_payload_string(args) -> str:
    """从 Args / dict / Mapping 上取整段 JSON 文本；多策略兜底，兼容 Coze 对 str.input 的多种落地名。"""
    names = (
        "str_input",  # 部分环境把 str.input 落成 str_input
        "payload",
        "input",
        "strinput",
        "input_",
        "content",
        "query",
        "body",
        "data",
    )
    s = _get_input_str(args, names)
    if s.strip():
        return s
    s = _coerce_payload_from_fields(args)
    if s.strip():
        return s
    s = _get_jsonish_str_from_args(args, prefer_brace=True)
    if s.strip():
        return s
    s = _get_first_nonempty_str_from_args(args, prefer_substrings=("{", '"'))
    return s or ""


def _unwrap_outer_json_string(s: str) -> str:
    """
    若上游把整段对象又包成 JSON 字符串（或多次），剥到最内层以 { 或 [ 开头再解析。
    """
    t = s.strip()
    for _ in range(5):
        if not t:
            return t
        if t[0] in "[{":
            return t
        try:
            inner = json.loads(t)
        except Exception:
            return t
        if not isinstance(inner, str):
            return t
        t = inner.strip()
    return t


def _is_mapping(x):
    try:
        from collections.abc import Mapping
        return isinstance(x, Mapping) and not isinstance(x, (str, bytes))
    except Exception:
        return isinstance(x, dict)


def _get_from_mapping(m, names):
    if m is None or not _is_mapping(m):
        return ""
    for n in names:
        if n not in m or m.get(n) is None:
            continue
        v = m.get(n)
        s = v if isinstance(v, str) else str(v)
        if s and str(s).strip():
            return str(s).strip()
    return ""


def _get_input_str(args, names):
    """从 Coze 的 Args / dict / Mapping 上按可能的名字取 str。"""
    if args is None:
        return ""
    if isinstance(args, str):
        return args.strip()
    s = _get_from_mapping(args, names)
    if s:
        return s
    for n in names:
        if hasattr(args, n):
            v = getattr(args, n, None)
            if v is None:
                continue
            t = v if isinstance(v, str) else str(v)
            if t and t.strip():
                return t.strip()
    if hasattr(args, "__dict__"):
        d = args.__dict__
        for n in names:
            if n in d and d[n] is not None:
                v = d[n]
                t = v if isinstance(v, str) else str(v)
                if t and t.strip():
                    return t.strip()
    for n in (
        "inputs",
        "params",
        "parameters",
        "kwargs",
    ):
        sub = getattr(args, n, None)
        t = _get_from_mapping(sub, names) if _is_mapping(sub) else ""
        if t:
            return t
    return ""


def _get_first_nonempty_str_from_args(args, prefer_substrings) -> str:
    """最后兜底：args 上任意一个非空 str；优先选包含 prefer_substring 的。"""
    if args is None:
        return ""
    seen = set()
    candidates = []

    def collect(obj):
        if obj is None:
            return
        d = _args_to_dict(obj)
        for v in d.values():
            if isinstance(v, str) and v.strip() and v not in seen:
                seen.add(v)
                candidates.append(v.strip())

    collect(args)
    for key in dir(args):
        if key.startswith("_"):
            continue
        try:
            v = getattr(args, key, None)
        except Exception:
            continue
        if isinstance(v, str) and v.strip() and v not in seen:
            seen.add(v)
            candidates.append(v.strip())
    if not candidates:
        return ""
    for sub in prefer_substrings:
        for c in candidates:
            if sub in c[:120]:
                return c
    return max(candidates, key=len)


def _args_to_dict(args):
    if args is None:
        return {}
    if isinstance(args, dict):
        return args
    if hasattr(args, "__dict__"):
        return {k: v for k, v in vars(args).items() if not k.startswith("_")}
    return {}


def _coerce_payload_from_fields(args) -> str:
    """
    试运行时平台可能不经过单个字符串入参，而是把 JSON 的键拆到 args 上（如 model_gender、items）。
    若检测到业务字段，拼成与接口一致的 JSON 再解析。
    """
    d = _args_to_dict(args)
    if "items" not in d or not isinstance(d.get("items"), list):
        return ""
    obj = {
        "schema_version": d.get("schema_version", 1),
        "model_gender": d.get("model_gender") or "",
        "items": d["items"],
    }
    return json.dumps(obj, ensure_ascii=False)


def _get_jsonish_str_from_args(args, prefer_brace: bool) -> str:
    """扫描 str：优先以 { 或 \" 开头（后者多为包了一层的 JSON 字符串）。"""
    d = _args_to_dict(args)
    for v in d.values():
        if not isinstance(v, str):
            continue
        t = v.strip()
        if not t:
            continue
        if t.startswith("{"):
            return t
        if prefer_brace and t[0] in ('"', "'") and "{" in t[:500]:
            return t
    for key in dir(args):
        if key.startswith("_"):
            continue
        try:
            v = getattr(args, key, None)
        except Exception:
            continue
        if not isinstance(v, str):
            continue
        t = v.strip()
        if not t:
            continue
        if t.startswith("{"):
            return t
        if prefer_brace and t[0] in ('"', "'") and "{" in t[:500]:
            return t
    return ""


def _out(parse_ok, input_valid, error_code, error_message, model_gender, item_count, first_image_url, items_json):
    return {
        "parse_ok": parse_ok,
        "input_valid": input_valid,
        "error_code": error_code,
        "error_message": error_message,
        "model_gender": model_gender,
        "item_count": item_count,
        "first_image_url": first_image_url,
        "items_json": items_json,
    }
```

**注意**：部分 Coze 版本要求 `return` 的 **key 与你在 UI 里登记的输出变量名完全一致**（区分大小写）。若报「输出缺失」，检查节点输出列表是否包含上表 8 个名字。

**试运行时若仍报 `input` 空字符串**：在代码里编辑 **`_resolve_raw_payload_string` 内的 `names` 元组**（或更早版本里的 `_get_input_str` 元组），把【代码】节点入参的**实际名字**放在第一位，例如只叫 `strinput` 则把 `strinput` 加进 `names`。

**试运行的 JSON 里 `image_url` 要完整**：例如 `https://via.placeholder.com/200.jpg`，不要写成被截断的 `https://via.place`（会触发 `INVALID_INPUT`）。

#### 2.3.1 常见错误：`Args' object has no attribute 'strip'`

- **原因**：用了 `def main(xxx: str)`，实际传入的是 `Args`，不能 `.strip()`。  
- **处理**：用本文 **2.3** 里 **`async def main(args)` + `_get_input_str`** 的版本。

#### 2.3.2 常见错误：`a coroutine was expected, got { ... }`

- **原因**：扣子**请求沙箱**里要求 `main` 为**异步**函数，普通 `def main` 虽 `return` 了 dict，仍会被判成「给了 dict 没给协程」。  
- **处理**：用 **`async def main(args) -> dict:`**（**2.3 整段**已用 async）。若少数旧环境反而**不允许** `async`，再改回 **`def main(args)` 且不带 async**（同一段逻辑，只改首行函数定义）。

#### 2.3.3 成功运行但仍显示 `入参为空`

- 试运行面板里，你填的 JSON 在 Coze 里**对应到哪个【代码】入参名**要一致。常见是 **`input`**：请在试运行里选择/填写 **`input` 这个字段**（或与你【开始】→【代码】连线绑定的名字相同）。  
- 把你在节点里看到的入参名补进代码：在 **`_resolve_raw_payload_string` 里的 `names` 元组**最前增加你的入参名（见 **2.3 整段 Python**）。
- 若你用的是「拆字段」的试运行（`model_gender`、`items` 分栏填），**不要**只绑一个空 `input`：要么仍提供一整段 JSON 到 `input`/`payload`，要么在【开始】里为 `items`（数组）和 `model_gender` 各建输出并接到代码入参，这样 `_coerce_payload_from_fields` 能拼出 JSON。

#### 2.3.4 试运行里开了 JSON 模式、写了 JSON，但运行结果里仍是 `input: ""`

这种情况是 **「界面上的 JSON」没有进到【代码】节点的 `input` 里**。

- 若你在**测试代码**里把 `input` 绑成了**蓝色变量** `payload`：运行时只会用**上游（一般是【开始】）里名叫 `payload` 的变量**的值。上游没设、没连线、或试跑没给 `payload` 赋值，**`input` 就会是空串**，和你在全局 JSON 编辑器里写的内容**无关**。
- **改法**（三选一，按你试跑的是「单节点」还是「整条工作流」来）：
  1. **整段工作流试跑**：在【开始】里为「用户输入 / 变量 `payload`」填好**同一份**整段 JSON 字符串；或让【开始】的默认变量名与【代码】入参名一致，并在**试运行输入**里给该变量填值。  
  2. **只测代码节点**：在「测试代码 / 入参」里，对 `input` **取消绑定** `payload`，**直接**把 JSON **粘贴成纯文本**到 `str` 类型的 `input` 中（或先临时改成「手写字符串」再运行）。  
  3. 不要依赖「只开了 JSON 模式」就自动给 `input` 赋值；以**运行结果 → 输入**里显示的为准——若仍是 `input: ""`，就按上两条直到那里出现**非空**的 JSON 字符串。

#### 2.3.5 节点运行记录里 `input` 已有长 JSON，代码仍报 `入参为空`

这是 **运行历史里能看到数据，但 Python 里 `args` 上的字段名与 `input` 不一致**（例如 UI 标成 `str.input`，沙箱里实际是 `str_input`），或整段被多包了一层 JSON 字符串。

- 把 **§2.3 最新整段 Python** 整段替换进【代码】节点：已包含 `str_input` 优先、`Mapping`、嵌套 `inputs/params`、**“任意非空 str 兜底”** 与 **`_unwrap_outer_json_string`**。  
- 若仍失败，在 `names` 元组**最前面**加上你在【代码】入参配置里看到的**原始变量名**（与 `str.` 前缀无关，以侧栏写的名为准）。

---

### 2.4 可粘贴代码（JavaScript，仅当你的节点不支持 Python 时）

```javascript
function isValidHttpsImageUrl(u) {
  u = String(u || "").trim();
  if (!u.startsWith("https://")) return false;
  try {
    const p = new URL(u);
    return p.protocol === "https:" && !!p.hostname;
  } catch (e) {
    return false;
  }
}

function main(payload) {
  const raw = String(payload || "").trim();
  if (!raw) {
    return out(false, false, "INVALID_JSON", "入参为空", "", 0, "", "[]");
  }
  let root;
  try {
    root = JSON.parse(raw);
  } catch (e) {
    return out(false, false, "INVALID_JSON", "JSON 解析失败", "", 0, "", "[]");
  }
  if (typeof root !== "object" || root === null) {
    return out(false, false, "INVALID_JSON", "根不是对象", "", 0, "", "[]");
  }
  const data = root.payload && typeof root.payload === "object" ? root.payload : root;
  let modelGender = String(data.model_gender || "").trim().toLowerCase();
  const items = data.items;
  if (!Array.isArray(items) || items.length === 0) {
    return out(true, false, "INVALID_INPUT", "items 必须为非空数组", modelGender, 0, "", "[]");
  }
  if (modelGender !== "male" && modelGender !== "female") {
    return out(true, false, "INVALID_INPUT", "model_gender 必须是 male 或 female", modelGender, items.length, "", JSON.stringify(items));
  }
  let firstUrl = "";
  for (let i = 0; i < items.length; i++) {
    const it = items[i];
    if (typeof it !== "object" || it === null) {
      return out(true, false, "INVALID_INPUT", "items 元素必须是对象", modelGender, items.length, "", JSON.stringify(items));
    }
    const url = String(it.image_url || "").trim();
    if (!isValidHttpsImageUrl(url)) {
      return out(true, false, "INVALID_INPUT", "每件衣物的 image_url 须为含域名的 https 链接（禁止 http://、以及仅 https:// 前缀）", modelGender, items.length, "", JSON.stringify(items));
    }
    if (i === 0) firstUrl = url;
  }
  return out(true, true, "", "", modelGender, items.length, firstUrl, JSON.stringify(items));
}

function out(parseOk, inputValid, errorCode, errorMessage, modelGender, itemCount, firstImageUrl, itemsJson) {
  return {
    parse_ok: parseOk,
    input_valid: inputValid,
    error_code: errorCode,
    error_message: errorMessage,
    model_gender: modelGender,
    item_count: itemCount,
    first_image_url: firstImageUrl,
    items_json: itemsJson,
  };
}
```

---

### 2.5 试运行时你怎么检查

1. 点【试运行】，`payload` 里粘测试 JSON（见文档顶部；`image_url` 用**完整** `https://` 占位图，如 `https://via.placeholder.com/200.jpg`）。  
2. 看代码节点输出：`parse_ok=true`、`input_valid=true`、`item_count` 有数字、`items_json` 非空。  
3. 故意把 `image_url` 改成 `http://...` 再跑，应出现 `input_valid=false`、`error_code=INVALID_INPUT`。仅写 `https://`（**无域名**）时也应为 `input_valid=false`（旧版只判前缀会误通过，请用 2.3 中已含 `_is_valid_https_image_url` 的整段代码）。

> 若你**不会写代码节点**：可跳过，用**一个大模型**节点，提示词里写「只输出解析后的 JSON，不要胡扯」，**不推荐长期这样**，仅用于练连线。

---

## 第三步：加「是否合法」的校验（强烈建议做）

**和第二步是否重复？** **第二步的 2.3 代码里已经做了一遍** `items` / `model_gender` / `https://` 的校验，并输出 `input_valid`。**所以不必再开第二个【代码】节点把同一套 if 写两遍。** 第三步的意图是：在**物理上有「分支」**——不合法时**先短路到【结束】**，**不要**继续连到**生图/贵插件**；实现上更常见的是用 **选择器 / 条件** 接第二步的 `input_valid`（`true` → 生图，`false` → 结束失败 JSON），**或**单独写一个很薄的失败分支。若你坚持「解析与校验分两个代码节点」也可以，那是**结构拆分**，但逻辑会与 2.3 **重复一份**，要自行维护一致。

在代码节点**后面**再建**选择器 / 条件**（或第二个仅拼失败 JSON 的薄代码节点，视平台能力）：

- `items` 必须非空。  
- 每条里 `image_url` 必须以 `https://` 开头（按你们产品规则）。  
- 若不是 → 在结束节点**直接返回**失败 JSON，例如：

```json
{
  "ok": false,
  "error_code": "INVALID_INPUT",
  "error_message": "入参不合法"
}
```

这样不会白白调用图像模型。

> 很多新手会跳过校验，一调试就**超时 / 白屏**，先留这一个分支会省时间。

### 3.1 第三步要做什么（一句话）

在画布上**造出「合法 / 不合法」两条路**：不合法时**只走到【结束】并返回 `ok: false`**，**不要**连到第四步的生图/插件。第二步代码已经给了 `input_valid` 和 `error_code` / `error_message`，第三步主要是**连线和变量映射**。

### 3.2 推荐做法 A：用「选择器 / 条件 / 分支」节点（不重复写校验）

**前提**：第二步【代码】节点能跑出 `input_valid`（Boolean）、`error_code`、`error_message`（等）。

1. 在【代码】和【生图/占位节点】（若还没建，可暂时用 **结束** 代替生图，先只测分支）**之间**插入一个节点，在 Coze 里常叫 **选择器、条件、IF、判断** 等。  
2. 把**上一步【代码】**的输出 **`input_valid`** 接到该节点的**条件输入**；条件写成：`input_valid` **等于** `true`（或「为真」）。  
3. **真分支**（`input_valid == true`）：**只**接到后续「**生图**」或你第四步要接的节点。  
4. **假分支**（`input_valid == false`）：**不要**进生图；**直接**接到【结束】，或先接一个**只做字符串拼接/模板**的节点再接到【结束】（见 3.4）。  
5. 在【结束】里，失败走假分支时，**输出**建议引用第二步代码吐出的 `error_code`、`error_message`（与 `coze_virtual_tryon_workflow.md` 的 `ok / error_code / error_message` 对齐），而不是写死成一句「入参不合法」——这样 App 能区分 `INVALID_JSON` 与 `INVALID_INPUT`。

**试运行自测**：

- 用文档顶部的**合法 JSON** 跑一遍：应走**真**分支。  
- 把某件 `image_url` 改成 `http://` 或删掉 `https` 再跑：应走**假**分支，且**不要**再执行生图节点（若已占位可观察执行顺序/日志里该节点为跳过或未执行）。

### 3.3 做法 B：没有条件节点时，用「薄」代码拼失败出参

若你所在版本**没有**清晰的条件节点，可再加一个**第二个【代码】**节点，但逻辑要**极薄**（不再重复 if 验 URL）：

- **入参**：从第二步接 `input_valid`、`error_code`、`error_message`（可再接 `model_gender` 等作占位）。  
- **逻辑**（概念）：若 `input_valid` 为 `true`，**原样**把后续才能用到的字段原样 `return` 给下游，或**空操作**；若 `input_valid` 为 `false`，`return` 一个仅含失败信息的结构给【结束】。

这样维护时要同时改**两处**引用的易错点仍在，**能选 A 尽量选 A**。

### 3.4 失败时【结束】节点里填什么

与 `docs/coze_virtual_tryon_workflow.md` 第五节对齐，**失败**时至少让 App 能解析（字段名以你结束节点能输出的为准）：

| 思路 | 说明 |
|------|------|
| **用第二步已有字段** | 结束里拼：`ok: false`，`error_code` ← 第二步的 `error_code`，`error_message` ← 第二步的 `error_message`，`result_image_url: null`（等）。 |
| **平台只支持字符串** | 用「文本 + 变量」拼成**整段 JSON 字符串**作为结束节点的 `output`。 |

`INVALID_JSON` 表示字符串都没解析对；`INVALID_INPUT` 表示 JSON 能解析，但 `items` / `image_url` / `model_gender` 不合规——二者在第二步里**已经**区分，结束节点**直接带过去**即可。

### 3.5 和第四步的衔接

完成第三步后，画布上应是：

`开始` → `解析代码` → `{ 条件 }`  
- **真** → 留给第四步「**生图**」；  
- **假** → **【结束】失败 JSON**。

**不要**让「假」分支也绕进生图。

---

## 第四步：接入「出图能力」（核心，但各账号插件不同）

与第三步衔接：只有 **`input_valid == true`** 的那条支路才进入本步；**不要**从「解析代码」**绕过**条件直连生图。

### 4.1 本步在做什么（一句话）

把**合法入参**交给「**图像生成**」或「**多模态+参考图**」类节点，用**提示词**约束成 **1 张**与本次衣物一致的**全身/半身上身效果图**（男/女模二选一、风格与 `docs/PRD_穿搭上身效果图与保存.md` 一致），并拿到 **`result_image_url` 或 `base64`** 给【结束】。

### 4.2 在 Coze 里怎么接（与插件名无关的通用步骤）

1. **安装插件**（若画布里没有）：左侧 **资源 / 我的插件** → 市场搜索 **通义万相、图像生成、文生图、图生图** 等，按你账号**已开通**的选一种（不同账号可见列表不同，**以你界面上有为准**）。  
2. **+ 添加节点** → 选**图像 / 插件**类节点，拖到 **条件为真** 的支路上（紧接在第三步「真」分支后）。  
3. **入参连线**（与插件面板字段名对齐，下表为**逻辑名**）：

| 你这边已有（来自解析代码） | 常见接到插件的槽位 |
|----------------------------|----------------------|
| `model_gender` | 或写入提示词里区分「男模 / 女模」 |
| `items_json` 或 `first_image_url` + 多图 | **参考图** 槽：按顺序接 `items[0..]` 的图（有的插件要 URL 列表，有的要逐张 `image1/image2`） |
| 固定提示词 + 插变量 | **正向提示词 / prompt / 文本** |

4. **参考图顺序**：与 App 发单时的 `items` 顺序一致（建议与 PRD 约定：上装 → 下装 → 外搭…）；若插件只支持 1 张，先用 **第一件** 试通，再按插件文档加多图。  
5. **读清「输出」字段名**：`image_url` / `url` / `data` / `result.b64` 等，在【结束】里要**同名引用**或经【代码】转成统一 `result_image_url`。

### 4.3 图像/万相用「生图提示词」模板（可直接复制，再把变量换成扣子引用）

下面默认 **中文**主提示；若你的模型/插件只认英文，可将「中文说明」意译成英文，**不要**改约束含义。

**模板 A：通用虚拟试穿（单段合成，1 张成图）**

```text
【任务】根据给定的一张或多张「衣物/单品」平铺或商品参考图，生成 1 张**穿搭上身效果图**。

【人物】使用**通用专业服装模特**（{model_gender}，全身可见，自然站姿，面向镜头略侧）。不要生成可辨认的真实名人面部；**不要**使用用户照片换脸。背景简洁（浅灰/影棚感），**不要**在画面中加入未提供的额外服装或配饰。

【服装】将参考图中的衣物，按「本次搭配方案」**穿在模特身上**，款式、颜色、质感需与参考图**一致**；各单品之间的层次关系合理（如内搭在外套下）。若有多张参考图，按上装/下装/外搭的层次组合到同一身造型。

【画幅与风格】时尚电商/lookbook 风格，真实布料光照与垂坠感，**平面合成感**强；避免夸张卡通、3D 游戏渲染。输出单张 1:1 或 3:4 竖图均可（以你插件默认比例为准）。

【禁止】出现文字/水印/价格标签；不生成未在参考图中出现的包袋鞋履，除非某张图本身就是该配件。
```

把 `{model_gender}` 在 Coze 里换成分支变量，例如**男**时替换为 `男性`、**女**时 `女性`；或用「if 节点 + 两版提示词」二选一（有的插件不接受自然语言写性别，就只用「女模/男模」二字）。

**模板 B：偏英文的插件（内容同 A，便于只认英文的模型）**

```text
Task: Create ONE full-body e-commerce lookbook image of a professional fashion model wearing the provided garment reference image(s). Match colors, style, and layering to the references; {gender_hint} model; plain studio background; no celebrity likeness; no extra items not in references; no text or watermark. Photorealistic fabric and lighting, flat 2D composite look, not 3D game style.
```

`{gender_hint}` 示例：`a male` / `a female`。

**模板 C：多参考图时补充一句（加在 A 的「【服装】」后）**

```text
按参考图出现的顺序，依次对应：第 1 张→上装/内搭，第 2 张→下装，第 3 张→外搭/外套；若件数与上述不一致，以「贴近常见穿搭逻辑」为优先。
```

> **说明**：你实际在节点里能填的**字符长度**、是否支持**负向提示（negative prompt）**因插件而异。若有「负面提示」框，可填：`blurry, deformed, extra limbs, text, logo, cartoon, 3D render, watermark`。

### 4.4 暂时没有生图插件：用「大模型」只做连线占位

仅用于**画布跑通、不接真实算力**；**上线前**必须换真生图/万相。两种写法选一种。

**4.4.1 只返回固定假 JSON（最快）**

- **系统提示词 / 角色**可留空或写：`你只做结构输出，不编造长文。`  
- **用户提示词**：

```text
不要解释。只输出**一行**合法 JSON，且键名固定如下（不要 markdown 代码块）：
{"ok":true,"error_code":null,"error_message":null,"result_image_url":"https://httpbin.org/image/png","result_image_base64":null}
```

若你们【结束】节点要求「字符串里的双引号转义」等，可在下一步用【代码】包一层；占位阶段以能 **parse 出 result_image_url** 为准。

**4.4.2 用 LLM 根据「上一步真实变量」拼 JSON（更贴近真接口）**

把解析代码的 `model_gender`、`item_count` 以变量**插入**下面 `{...}` 处（在 Coze 用「引号 + 引上游输出」不要手写死）：

```text
你是对接 API 的助手。根据入参，只输出**一行** JSON，不要 markdown。字段与含义：
- ok: 固定 true
- result_image_url: 固定 "https://httpbin.org/image/png"
- result_image_base64: null
- error_code, error_message: null
- meta: 对象，含 model_gender 字符串与 item_count 数字（用本次入参：model_gender={model_gender}, item_count={item_count}）

除上述外不要输出任何文字。
```

### 4.5 输出接到哪里

- 生图/插件：把「图 URL 或 base64」接到后续 **【代码】或【结束】**（见**第五步**），并映射成 `coze_virtual_tryon_workflow.md` 的 `ok` / `result_image_url` / `result_image_base64`。  
- 生图**失败**（插件报超时/策略）：在插件节点后的分支或【代码】里设 `ok: false`，`error_code` 用文档里的 `MODEL_ERROR` / `TIMEOUT` 等（与第六步、PRD 一致）。

### 4.6 自测建议

- 先用**合法**、**可公网打开** 的 `https` 小图测（如 `via.placeholder` 或你们 OSS 长链）。  
- 看节点日志：若写「**拉取参考图失败**」，多半是 `image_url` 过期、防盗链、或内网无法访问；与 PRD「签名时效」一起排查。  
- 占位 LLM 阶段：**不要**在 App 里当真图展示给用户做验收；仅验证「**结束节点 JSON 形状**」正确。

### 4.7 和第五步的衔接

第四步产出「**成功时的图或占位 URL**」后，在【结束】里与 **第三步的失败分支** 合并成**同一套**出口字段（`ok`、错误时 `error_code` 等），避免 App 要解析两种完全不同的 JSON 顶层结构。

### 4.8 万象 `background_generation_v2` 等：只有 `base_image_url` + `ref_image_url` 时，多件衣怎么传？

部分通义万相节点在 Coze 里**只暴露两个图链参数**（基底图 + 参考图），**不能**在不处理的情况下把 `items` 里 **3 张独立 URL** 原样塞满「第三张」——没有第三个槽位。

| 目标 | 建议 |
|------|------|
| **三件都要参与、且外套在最外** | **生图前**把 3 张商品图**拼成 1 张**（如横排：左=外套、中=内搭、右=裤子），产出**一个**可公网访问的 `https` URL，填入 **`base_image_url`**；在 **`ref_prompt`** 中写明「从左到右依次为外套、内搭、下装；成图时外套在最外、内搭其次、下身为裤装」。`ref_image_url` 可留空或作辅图。 |
| **暂时不拼长图** | 用 **`base_image_url` = 外套**，**`ref_image_url` = 内搭+裤子拼在一张上**（仍须合成 1 张）。**不要**指望只传两件、第三件纯靠文字描述还能稳定还原细节。 |
| **层次** | 节点一般**没有**「外套层级」专用开关；**由外到内**靠 **`ref_prompt` / 负向提示** 写清，并与参考图内容一致。 |
| **长期** | 若产品要求 **N 张各自独立进模型**，需查同工作区是否有**多 reference** 的万相/图像节点，或在 **App / 后端** 完成拼/合图再进工作流。 |

---

## 第五步：把结果接到「结束」

1. 点 **【结束】** 节点。  
2. 在结束节点里，把**输出**设为一个 **String**，例如叫 `output`（或和发布接口文档一致的名字）。  
3. 在「**输出 / 参数映射**」里，用 **表达式/引用** 拼出最终给 App 的 **JSON 字符串**（和 `coze_virtual_tryon_workflow.md` 里一致）：

   - 成功时：`"ok": true, "result_image_url": "..."`  
   - 失败时：`"ok": false, "error_code": "..."`  

   很多平台支持「**文本模板 + 插变量**」；否则再回到**代码**节点拼 JSON 字符串，输出到结束。

4. 若结束节点**要求**是对象而不是字符串：按平台选 **Object / JSON** 类型，字段对齐我们文档里的 `ok`、`error_code`、`result_image_url`。

---

## 第六步：连线检查（别漏）

- **开始** → **解析/校验** → **生图**（或占位）→ **结束**  
- 若有**两个分支**（成功 / 失败），失败分支**也要**能连到**结束**（用两个不同输出或同一 `output` 用变量区分）。  
- 在画布上**从输出点拖到输入点**，线变实线即连上（有的版本要点击「+」从节点右侧伸出）。

---

## 第七步：试运行（点绿色「试运行 / 测试」）

1. 点界面上的 **【试运行 / 测试运行】**（你截图里底部偏右的绿色按钮）。  
2. 在弹窗里给 **开始** 的变量**填入整段**测试 JSON 字符串（方式 A）或分字段。  
3. 看**每一步**是否变绿/出日志；在**结束**看 `output` 内容是不是合法 JSON。  
4. 若某一步**红色**：点开该节点看**错误信息**（多数字段名写错、类型不对、没发布插件权限）。

---

## 第八步：发布与拿 API（给以后 App 用）

1. 点右上角 **【发布】**，按引导发布到 **API / 对话流**（以你实际产品为准，常见是**发布为 API**）。  
2. 在「**API 文档 / 鉴权**」里记下：  
   - **URL**、**请求方法 (POST)**、**Token / Personal Access Token**、**入参是放在 body 的哪个字段**（有的要写 `input` 或 `parameters`）。  
3. 把和「开始」**变量名一致** 的入参，留给 App 开发按 `http.post` 发。

> **注意**：和 `docs/coze_virtual_tryon_workflow.md` 对齐时，如果 App 发 `{ "payload": { ... } }`，要在扣子「开始」里**要么**只收一个 `payload` 字符串，**要么**在 Coze 侧配「HTTP 体映射」到开始变量（依发布方式而定）。

---

## 你当前截图对应的最短路径（小结）

1. 点【开始】→ 定好 **1 个字符串入参** `payload`。  
2. 点【+ 添加节点】→ **代码**：解析 `payload` JSON。  
3. 再点【+ 添加节点】→ **代码或条件**：不合法就拼失败 JSON 给【结束】。  
4. 点【+ 添加节点】→ **图像插件/万相**（需先装插件）→ 接参考图与**提示词**（见 **第四步 §4.2～§4.3**；暂无插件用 **§4.4** 大模型占位）。  
5. 点【结束】→ 输出**统一 JSON 字符串/对象**（`ok` + 图或错误码）。  
6. **串联节点** → **试运行** → 改错 → **发布**。

---

## 常见卡点

| 现象 | 可能原因 | 可怎么做 |
|------|----------|----------|
| 开始没有「输入」 | 没点开开始或没保存 | 再点开始，看右侧配置 |
| 没有图像插件 | 没从插件市场加 | 左侧资源 → 插件 → 去市场搜「万相 / 图像」 |
| 试运行超时 | 外网图拉取慢 / 生图慢 | 缩短流程，先本地占位 URL 测通 |
| 结束拿不到图 | 结束节点**没绑**上一步的变量 | 在结束里用「引用」选上游节点输出 |

---

## 和本仓库其它文档的对应关系

- **入参/出参字段含义**：`docs/coze_virtual_tryon_workflow.md`  
- **产品规则（整单失败、男/女模、只存相册）**：`docs/PRD_穿搭上身效果图与保存.md`  

你先把**代码解析 + 结束 JSON** 跑通，再换真 **Supabase 签名 URL** 做联调。若你愿意贴一张**开始节点**与**结束节点**的右侧配置截图（可打码），我可以按你当前 Coze 版本把「变量名」改写成一版**完全可对号入座**的清单。

---

**最后**：第一次建工作流，**不要**一次做完全部校验+万相+分支；**第一目标**是「**开始**进一段 JSON，**结束**出一段**固定**成功 JSON」。第二步再换真插件，第三步再加失败分支。这样最省时间。
