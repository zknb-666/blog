---
title: "从 Hexo 到 Jekyll：Butterfly 主题移植与博客迁移实践"
date: 2026-12-27 00:00:00 +0800
description: "记录将 Hexo Butterfly 移植为 Jekyll 主题、迁移现有博客，并通过自动化测试修复模板、路由与页头页脚问题的完整过程。"
cover: /images/posts/20261227/cover.jpg
categories:
  - 教程
tags:
  - Hexo
  - Jekyll
  - Butterfly
  - 博客迁移
---

## 迁移背景

这次迁移的目标不是重新设计一套博客，而是在保留 [Hexo Butterfly](https://github.com/jerryc127/hexo-theme-butterfly) 视觉和交互的前提下，将主题移植到 Jekyll，并把现有文章、页面和静态资源迁移过去。

最终拆分为两个部分：

- [jekyll-butterfly](https://github.com/zknb-666/jekyll-butterfly)：可复用的主题，包含布局、组件、样式、脚本和 Ruby 插件。
- `blog`：实际网站，只保存文章、页面、个人配置和图片等内容。

这个边界很重要。主题负责“如何渲染”，博客负责“渲染什么”，个人链接、图片和站点信息不应写死在主题模板中。

## 一、建立 Hexo 与 Jekyll 的对应关系

Hexo Butterfly 使用 Pug、Node.js Helper 和 Hexo 标签插件；Jekyll 则使用 Liquid、Ruby 插件和 Generator。移植时首先要建立能力映射，而不是逐行翻译 Pug。

| Hexo Butterfly | Jekyll 实现 |
| --- | --- |
| Pug 布局与 include | `_layouts`、`_includes` 中的 Liquid 模板 |
| `theme.xxx` 配置 | `_data/butterfly.yml`，通过 `site.data.butterfly` 读取 |
| Hexo Helper | `_plugins/butterfly/` 中的 Ruby 方法和 `bf_*` Liquid 过滤器 |
| `note`、`tabs` 等标签插件 | Ruby 编写的 Liquid Tag 和 Block |
| 首页、归档、标签、分类生成器 | `Jekyll::Generator` |
| marked 与 highlight.js 输出结构 | kramdown、Rouge 加 HTML 后处理 |
| Hexo 资源与前端交互 | 尽量复用原有 CSS、JavaScript、DOM 和 class 名 |

主题插件入口只负责加载各个模块：

- `core.rb`：配置、日期、URL、文本和文章数据等基础能力。
- `helpers.rb`：TOC、相关文章、标签云、分类树等 HTML 生成逻辑。
- `filters.rb`：把 Ruby 方法注册为 Liquid 过滤器。
- `tags.rb`：实现 Butterfly 的 Markdown 标签插件。
- `markdown.rb`：处理标题锚点、代码块和外部链接。
- `generators.rb`：生成列表页、归档页、标签页、分类页和搜索索引。

这样拆分后，模板不再承担复杂计算，路由和内容处理也有明确归属。

## 二、模板移植的关键是保持 DOM 契约

Butterfly 的大量交互依赖既有 DOM 结构和 class 名，例如目录、深色模式、右侧工具栏、搜索弹窗和代码块工具。如果只追求页面“看起来差不多”，却随意修改节点层级，原主题 JavaScript 很容易失效。

因此，本次移植采用了“保留 DOM 契约”的方式：

1. 将 Pug 布局拆成 Jekyll 的 `default`、`home`、`post`、`page`、`archive`、`tag` 和 `category` 布局。
2. 将页头、页脚、侧栏、文章卡片、分页和第三方组件拆成 Liquid include。
3. 保留原版 CSS 选择器和 JavaScript 所需的元素 ID、class 与数据属性。
4. 在默认布局中统一计算页面类型 `pt`，让文章、普通页面、归档、标签和分类走各自的渲染分支。

这也说明，主题移植并不只是把模板语法从 Pug 换成 Liquid，更重要的是让最终 HTML 与前端脚本之间保持兼容。

## 三、自己生成路由，而不是只依赖默认分页

为了使迁移前后的 URL 尽量一致，主题使用 Generator 统一生成以下页面：

```text
/
├── page/2/
├── archives/
│   ├── 2025/
│   ├── 2025/01/
│   └── page/2/
├── tags/<tag>/
├── categories/<parent>/<child>/
└── search.xml
```

首页、归档、标签和分类共享同一套分页逻辑，但每页文章数可以分别配置。嵌套分类会按照完整路径生成，标签目录保留 UTF-8 名称，模板输出链接时再进行 URL 编码。

Generator 还负责两件容易被忽略的工作：

- 生成与 `hexo-generator-search` 结构一致的 `search.xml`，供本地搜索脚本读取。
- 为文章补充默认封面、更新时间和前后文章关系，避免每个 Liquid 模板重复计算。

这里不能直接套用 Jekyll 默认分页就宣布完成，因为默认分页并不能覆盖归档、标签和嵌套分类的完整路由。

## 四、处理 Markdown 与代码块兼容性

文章迁移看起来只是复制 Markdown，实际还有几个细节。

### 1. 标题锚点

Butterfly 的目录依赖标题 ID 和 `.headerlink`。移植后在 kramdown 输出上补充标题锚点，并保留中文标题，避免 TOC 链接无法定位。

### 2. 代码块结构

Hexo Butterfly 使用 `figure.highlight`、行号栏和代码栏组成的表格结构。Jekyll 常用 Rouge，两者的默认 HTML 并不相同，因此需要：

- 将 Rouge 的高亮 token 映射为 highlight.js 风格的 class。
- 把代码块重组为 Butterfly 所需的 `figure.highlight` 结构。
- 保留复制按钮、语言标签和行号所需的数据与节点。

### 3. 代码中的 Liquid 语法

Liquid 会在 Markdown 转换前执行。如果代码示例里出现 Liquid 标记，就可能被误当成模板语句。主题在渲染前保护 fenced code 和行内代码中的 Liquid 分隔符，渲染后再恢复，避免技术文章中的示例被模板引擎执行。

## 五、迁移站点配置与内容

站点级配置放在博客的 `_config.yml` 中，例如：

```yaml
url: "https://blog.zknb.top"
baseurl: ""
permalink: /:year/:month/:day/:title/

tag_dir: tags
category_dir: categories
archive_dir: archives

markdown: kramdown
highlighter: rouge
```

Butterfly 自身的配置则集中到 `_data/butterfly.yml`。文章继续使用 YAML Front Matter 声明标题、日期、封面、分类和标签，原来的 Markdown 正文与静态图片可以保留。

迁移时还需要检查：

- 文章日期和永久链接是否发生变化。
- 图片路径是站点根路径还是相对路径。
- 中文标签、中文分类和嵌套分类是否能正常生成。
- `baseurl` 为空或子目录部署时，CSS、JavaScript 和搜索索引路径是否正确。
- 原 Hexo 标签插件是否在 Jekyll 中有对应实现。

## 六、上线巡检发现的问题与修复

真正暴露问题的往往不是构建阶段，而是点击页面、检查链接和比对实际渲染之后。

### 1. 页脚背景没有按预期显示

`footer_img` 必须是实际的图片 URL，设为布尔值 `true` 不能生成有效的背景样式。修复后，页脚通过背景路径过滤器输出图片，并补充与页头一致的暗色遮罩：

```css
#footer:before {
  position: absolute;
  width: 100%;
  height: 100%;
  background-color: var(--mark-bg);
  content: '';
}
```

文章页还需要使用自己的图片，而不是始终读取全局默认图。现在文章页脚的取值顺序为：

```text
top_img → cover → footer_img
```

其他页面仍使用全局 `footer_img`，因此文章可以拥有独立封面，普通页面的配置又不受影响。

### 2. 自动页面没有使用正确的头部图片与标题

归档、单个标签和单个分类页面由 Generator 创建，不能只依赖菜单 Markdown 文件中的 `top_img`。它们应分别读取 `archive_img`、`tag_img`、`category_img`，以及对应的按标签或分类覆盖配置。

归档总页还存在标题为空的问题，因为普通页面的标题回退逻辑无法推断当前是归档页。修复后，归档分支调用专门的归档标题方法，正确显示“归档”、年度或月度标题。

### 3. 中文标签被重复编码

中文标签链接曾出现类似下面的结果：

```text
/tags/%25E6%2595%2599%25E7%25A8%258B/
```

原因是标签 URL 在 `tag_url` 中已经做过一次百分号编码，标签云渲染时又调用了一次编码函数，导致 `%` 被编码为 `%25`，最终访问 404。

修复方式不是更换编码函数，而是明确每一层的职责：URL 生成方法负责编码，模板只负责添加站点根路径，不再重复编码。

```ruby
href = url_for(site, tag_url(site, name))
```

修复后，标签云和侧栏标签都生成单次编码链接，中文标签页可以正常返回文章列表。

## 七、用自动化测试防止“看起来已经迁移完成”

本次测试分为两类。

第一类是视觉与结构对比：对 Hexo 基准站和 Jekyll 站的相同 URL 截图，冻结动画和动态时间后进行像素差异比较，同时比较主要 DOM 结构。它用于发现布局偏移和节点缺失。

第二类是真实浏览器功能测试，使用 Playwright 检查：

- 首页分页、文章卡片和侧栏数据。
- 深色模式、返回顶部、隐藏侧栏等交互。
- 本地搜索弹窗、`search.xml` 请求和搜索结果。
- 文章目录、代码块、相关文章、阅读模式与图片灯箱。
- 标签插件、归档、分类、友链和 404 页面。
- 中文标签只编码一次，并且链接确实返回 200。
- 归档页头显示正确标题，文章页脚使用文章封面并带有遮罩。
- 移动端菜单和移动端目录。

常用验证命令为：

```bash
bundle exec jekyll build
npm --prefix tests run test:functional
```

本轮主题功能回归共 42 项，全部通过。相比只检查“构建成功”，这些断言更能证明迁移后的页面真正可用。

## 八、部署时需要注意自定义插件

主题使用了本地 Ruby 插件和 Liquid 标签，因此部署平台必须允许在构建阶段加载这些插件。不能想当然地认为所有支持 Jekyll 的托管服务都会执行 `_plugins` 中的代码；如果平台使用安全模式或只支持白名单插件，就需要通过 CI 完成构建，再发布生成的 `_site`。

上线后还应至少复查一次：

- 首页、文章、归档、标签和分类页面状态码。
- 中文 URL 与静态资源请求。
- 搜索索引和主要 JavaScript 交互。
- 浏览器控制台错误与第三方评论服务状态。

## 总结

这次迁移最重要的经验有三点：

1. **保持契约**：优先保持 DOM、URL、配置和交互行为，再讨论实现语言的变化。
2. **分清边界**：通用能力进入主题，个人文章与配置留在博客，避免互相污染。
3. **验证行为**：截图只能发现一部分问题，真实点击、请求和链接检查同样不可缺少。

Jekyll 版本的 Butterfly 并不是对原主题的简单仿制，而是通过 Liquid、Ruby 插件和自动化测试重新建立了一套可维护、可复用的渲染流程。后续新增文章或调整主题时，也能在同一套边界和测试体系下继续迭代。
