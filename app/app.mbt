///|
using @views {
  button,
  column,
  container,
  divider,
  frame,
  row,
  scroll_view,
  searchbar,
  text,
  text_field,
  virtual_list,
}

///|
pub struct Feed {
  title : String
  xml_url : String
}

///|
pub struct Article {
  id : String
  title : String
  feed : String
  published : String
  body : String
}

///|
pub enum Status {
  Ready
  ArticlesLoaded(Int32)
  ArticlesFallback(String)
  OpmlImporting
  OpmlLoaded(Int32)
  OpmlFailed(String)
  OpmlEmptyPath
  OpmlCancelled
  ArticleOpened(String)
  BackToList
  ReadStateLoaded(Int32)
  ReadStateMissing
  ReadStateReadFailed(String)
  ReadStateSaved(Int32)
  ReadStateSaveFailed(String)
  ReadStateSaveCancelled
  ThemeChanged(Bool)
  LocaleChanged(String)
}

///|
pub struct Model {
  articles : Array[Article]
  feeds : Array[Feed]
  query : String
  import_path : String
  selected_id : String?
  read_ids : Array[String]
  dark : Bool
  locale : String
  status : Status
  article_offset : @core.Point
  feeds_offset : @core.Point
  detail_offset : @core.Point
}

///|
pub(all) enum Msg {
  QueryChanged(String)
  ImportPathChanged(String)
  ImportRequested
  ImportTextLoaded(String)
  ImportFailed(String)
  ImportCancelled
  ArticleFixtureLoaded(String)
  ArticleFixtureFailed(String)
  ArticleFixtureCancelled
  ReadStateLoaded(String)
  ReadStateMissing
  ReadStateReadFailed(String)
  OpenArticle(String)
  BackToList
  ReadStateWriteSucceeded
  ReadStateWriteFailed(String)
  ReadStateWriteCancelled
  ToggleTheme
  ToggleLocale
  ArticleScrolled(@core.Point)
  FeedsScrolled(@core.Point)
  DetailScrolled(@core.Point)
}

///|
const ARTICLE_FIXTURE_PATH : String = "fixtures/sample_feed.json"

///|
const DEFAULT_IMPORT_PATH : String = "fixtures/sample.opml"

///|
const READ_STATE_PATH : String = "moreader-read-state.txt"

///|
const EMBEDDED_READ_STATE : String = "offline-4\n"

///|
const EMBEDDED_OPML : String = "<opml version=\"2.0\"><head><title>MoReader Sample Subscriptions</title></head><body>" +
  "<outline text=\"Local First Weekly\" title=\"Local First Weekly\" type=\"rss\" xmlUrl=\"https://example.invalid/local-first.xml\"/>" +
  "<outline text=\"Design Systems Notes\" title=\"Design Systems Notes\" type=\"rss\" xmlUrl=\"https://example.invalid/design-systems.xml\"/>" +
  "<outline text=\"中文阅读实验\" title=\"中文阅读实验\" type=\"rss\" xmlUrl=\"https://example.invalid/chinese-experiments.xml\"/>" +
  "</body></opml>"

///|
const EMBEDDED_FEED_JSON : String = "{\"articles\":[" +
  "{\"id\":\"offline-1\",\"title\":\"Local-first reading without a server\",\"feed\":\"Local First Weekly\",\"published\":\"2026-12-20\",\"body\":\"# Local-first reading without a server\\n\\nA reader can feel fast even when it is completely offline. This spike keeps every article in a local fixture and treats the network as a later feature.\\n\\n## Two small habits\\n\\n- Keep read state in a plain local file.\\n- Import subscriptions from an OPML document.\\n\\n> The core offline reader does not wait for a network connection.\"}" +
  ",{\"id\":\"offline-2\",\"title\":\"Designing calm offline interfaces\",\"feed\":\"Design Systems Notes\",\"published\":\"2026-12-18\",\"body\":\"# Designing calm offline interfaces\\n\\nOffline tools should explain their state without making absence feel like an error.\\n\\n## Feedback that stays close\\n\\n1. Show the active query.\\n2. Mark read articles directly in the list.\\n3. Keep destructive actions out of the reading path.\"}" +
  ",{\"id\":\"offline-3\",\"title\":\"中文 RSS 离线阅读实验\",\"feed\":\"中文阅读实验\",\"published\":\"2026-12-16\",\"body\":\"# 中文 RSS 离线阅读实验\\n\\n本地优先意味着：即使没有网络，阅读、搜索和已读记录仍然可以工作。\\n\\n## 本轮验证内容\\n\\n- 从本地 OPML 文件导入订阅列表\\n- 在离线文章列表中按标题搜索\\n- 打开文章并保存已读状态\\n\\n> 搜索和阅读都不依赖远程服务。\"}" +
  ",{\"id\":\"offline-4\",\"title\":\"Building a tiny OPML importer\",\"feed\":\"Local First Weekly\",\"published\":\"2026-12-14\",\"body\":\"# Building a tiny OPML importer\\n\\nOPML is a small XML format for exchanging subscription lists. For this MVP we only need feed titles and `xmlUrl` values.\\n\\n## MVP rules\\n\\n- Ignore ordinary folders without `xmlUrl`.\\n- Accept both opening and self-closing outlines.\\n- Decode XML entities with the parser.\"}" +
  "]}"

///|
fn feed_from_outline(element : @xml.XmlElement) -> Feed? {
  guard element.name == "outline" else { return None }
  guard element.get("xmlUrl") is Some(raw_url) else { return None }
  let xml_url = raw_url.trim().to_owned()
  if xml_url == "" {
    return None
  }
  let title = match element.get("title") {
    Some(value) if value.trim().to_owned() != "" => value
    _ =>
      match element.get("text") {
        Some(value) if value.trim().to_owned() != "" => value
        _ => "Untitled feed"
      }
  }
  Some(Feed::{ title, xml_url, })
}

///|
pub fn parse_opml(text : String) -> Result[Array[Feed], String] {
  let events = @xml.Reader::from_string(text).read_events_until_eof() catch {
    _ => return Err("invalid OPML XML")
  }
  let feeds : Array[Feed] = []
  for event in events {
    match event.kind {
      @xml.EventKind::Start(element) =>
        match feed_from_outline(element) {
          Some(feed) => feeds.push(feed)
          None => ()
        }
      @xml.EventKind::Empty(element) =>
        match feed_from_outline(element) {
          Some(feed) => feeds.push(feed)
          None => ()
        }
      _ => ()
    }
  }
  if feeds.is_empty() {
    return Err("OPML contains no feed outlines")
  }
  Ok(feeds)
}

///|
fn required_json_string(
  fields : Map[String, @json.Json],
  key : String,
) -> Result[String, String] {
  match fields.get(key) {
    Some(@json.Json::String(value)) if value.trim().to_owned() != "" =>
      Ok(value)
    Some(@json.Json::String(_)) => Err("article field '" + key + "' is empty")
    Some(_) => Err("article field '" + key + "' must be a string")
    None => Err("article is missing field '" + key + "'")
  }
}

///|
fn article_from_json(value : @json.Json) -> Result[Article, String] {
  let fields = match value {
    @json.Json::Object(fields) => fields
    _ => return Err("article must be a JSON object")
  }
  let id = match required_json_string(fields, "id") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let title = match required_json_string(fields, "title") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let feed = match required_json_string(fields, "feed") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let published = match required_json_string(fields, "published") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let body = match required_json_string(fields, "body") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  Ok(Article::{ id, title, feed, published, body, })
}

///|
pub fn parse_feed_json(text : String) -> Result[Array[Article], String] {
  let root = @json.parse(text) catch { _ => return Err("invalid feed JSON") }
  let fields = match root {
    @json.Json::Object(fields) => fields
    _ => return Err("feed JSON root must be an object")
  }
  let items = match fields.get("articles") {
    Some(@json.Json::Array(items)) => items
    Some(_) => return Err("feed JSON 'articles' must be an array")
    None => return Err("feed JSON is missing 'articles'")
  }
  if items.is_empty() {
    return Err("feed JSON contains no articles")
  }
  let articles : Array[Article] = []
  for item in items {
    match article_from_json(item) {
      Ok(article) => articles.push(article)
      Err(message) => return Err(message)
    }
  }
  Ok(articles)
}

///|
pub fn parse_read_state(text : String) -> Array[String] {
  let ids : Array[String] = []
  for line in text.split("\n") {
    let id = line.trim().to_owned()
    if id != "" && !ids.contains(id) {
      ids.push(id)
    }
  }
  ids
}

///|
pub fn serialize_read_state(ids : Array[String]) -> String {
  let out = StringBuilder()
  for id in ids {
    out.write_string(id)
    out.write_string("\n")
  }
  out.to_string()
}

///|
pub fn Model::new() -> Model {
  let articles = match parse_feed_json(EMBEDDED_FEED_JSON) {
    Ok(value) => value
    Err(_) => []
  }
  let feeds = match parse_opml(EMBEDDED_OPML) {
    Ok(value) => value
    Err(_) => []
  }
  let origin = @core.Point::new(x=0.0, y=0.0)
  {
    articles,
    feeds,
    query: "",
    import_path: DEFAULT_IMPORT_PATH,
    selected_id: None,
    read_ids: [],
    dark: false,
    locale: "en-US",
    status: Ready,
    article_offset: origin,
    feeds_offset: origin,
    detail_offset: origin,
  }
}

///|
fn init_model(
  environment : @services.AppEnvironment,
) -> (Model, @moui.Effect[Msg]) {
  let files = environment.services().files()
  let fixture_effect = files
    .read_text(ARTICLE_FIXTURE_PATH)
    .effect(map=fn(result) {
      match result {
        @services.Success(text) => ArticleFixtureLoaded(text)
        @services.Failure(error) => ArticleFixtureFailed(error.message)
        @services.Cancelled => ArticleFixtureCancelled
      }
    })
  let read_effect = files
    .read_text(READ_STATE_PATH)
    .effect(map=fn(result) {
      match result {
        @services.Success(text) => Msg::ReadStateLoaded(text)
        @services.Failure(error) =>
          if error.code == "not-found" {
            Msg::ReadStateMissing
          } else {
            Msg::ReadStateReadFailed(error.message)
          }
        @services.Cancelled => Msg::ReadStateMissing
      }
    })
  (Model::new(), @moui.Effect::batch([fixture_effect, read_effect]))
}

///|
fn matches_query(article : Article, needle : String) -> Bool {
  needle == "" || article.title.to_lower().contains(needle)
}

///|
pub fn filtered_articles(model : Model) -> Array[Article] {
  let needle = model.query.trim().to_owned().to_lower()
  if needle == "" {
    return model.articles
  }
  model.articles.filter(article => matches_query(article, needle))
}

///|
fn selected_article(model : Model) -> Article? {
  match model.selected_id {
    Some(id) =>
      match find_article(model.articles, id) {
        Some(article) => Some(article)
        None => None
      }
    None => None
  }
}

///|
fn find_article(articles : Array[Article], id : String) -> Article? {
  for article in articles {
    if article.id == id {
      return Some(article)
    }
  }
  None
}

///|
fn write_read_state(
  environment : @services.AppEnvironment,
  read_ids : Array[String],
) -> @moui.Effect[Msg] {
  environment
  .services()
  .files()
  .write_text(READ_STATE_PATH, serialize_read_state(read_ids))
  .effect(map=fn(result) {
    match result {
      @services.Success(_) => ReadStateWriteSucceeded
      @services.Failure(error) => ReadStateWriteFailed(error.message)
      @services.Cancelled => ReadStateWriteCancelled
    }
  })
}

///|
pub fn update(
  model : Model,
  msg : Msg,
  environment : @services.AppEnvironment,
) -> (Model, @moui.Effect[Msg]) {
  match msg {
    QueryChanged(query) => {
      let needle = query.trim().to_owned().to_lower()
      let selected_id = match model.selected_id {
        Some(id) =>
          match find_article(model.articles, id) {
            Some(article) if matches_query(article, needle) => Some(id)
            _ => None
          }
        None => None
      }
      ({ ..model, query, selected_id, }, @moui.Effect::none())
    }
    ImportPathChanged(path) =>
      ({ ..model, import_path: path, }, @moui.Effect::none())
    ImportRequested => {
      let path = model.import_path.trim().to_owned()
      if path == "" {
        return ({ ..model, status: OpmlEmptyPath, }, @moui.Effect::none())
      }
      let effect = environment
        .services()
        .files()
        .read_text(path)
        .effect(map=fn(result) {
          match result {
            @services.Success(text) => ImportTextLoaded(text)
            @services.Failure(error) => ImportFailed(error.message)
            @services.Cancelled => ImportCancelled
          }
        })
      ({ ..model, status: OpmlImporting, }, effect)
    }
    ImportTextLoaded(text) =>
      match parse_opml(text) {
        Ok(feeds) => {
          let origin = @core.Point::new(x=0.0, y=0.0)
          (
            {
              ..model,
              feeds,
              feeds_offset: origin,
              status: OpmlLoaded(feeds.length()),
            },
            @moui.Effect::none(),
          )
        }
        Err(message) =>
          ({ ..model, status: OpmlFailed(message), }, @moui.Effect::none())
      }
    ImportFailed(message) =>
      ({ ..model, status: OpmlFailed(message), }, @moui.Effect::none())
    ImportCancelled =>
      ({ ..model, status: OpmlCancelled, }, @moui.Effect::none())
    ArticleFixtureLoaded(text) =>
      match parse_feed_json(text) {
        Ok(articles) =>
          (
            { ..model, articles, status: ArticlesLoaded(articles.length()), },
            @moui.Effect::none(),
          )
        Err(message) =>
          (
            { ..model, status: ArticlesFallback(message), },
            @moui.Effect::none(),
          )
      }
    ArticleFixtureFailed(message) =>
      ({ ..model, status: ArticlesFallback(message), }, @moui.Effect::none())
    ArticleFixtureCancelled =>
      (
        { ..model, status: ArticlesFallback("fixture read cancelled"), },
        @moui.Effect::none(),
      )
    ReadStateLoaded(text) => {
      let read_ids = parse_read_state(text)
      let status = match model.status {
        Ready => Status::ReadStateLoaded(read_ids.length())
        _ => model.status
      }
      ({ ..model, read_ids, status, }, @moui.Effect::none())
    }
    ReadStateMissing => {
      let status = match model.status {
        Ready => Status::ReadStateMissing
        _ => model.status
      }
      ({ ..model, status, }, @moui.Effect::none())
    }
    ReadStateReadFailed(message) =>
      ({ ..model, status: ReadStateReadFailed(message), }, @moui.Effect::none())
    OpenArticle(id) =>
      match find_article(model.articles, id) {
        Some(article) => {
          let already_read = model.read_ids.contains(id)
          let read_ids = if already_read {
            model.read_ids
          } else {
            model.read_ids + [id]
          }
          let origin = @core.Point::new(x=0.0, y=0.0)
          let effect = if already_read {
            @moui.Effect::none()
          } else {
            write_read_state(environment, read_ids)
          }
          (
            {
              ..model,
              selected_id: Some(id),
              read_ids,
              status: ArticleOpened(article.title),
              detail_offset: origin,
            },
            effect,
          )
        }
        None => ({ ..model, selected_id: None, }, @moui.Effect::none())
      }
    BackToList =>
      (
        {
          ..model,
          selected_id: None,
          status: BackToList,
          detail_offset: @core.Point::new(x=0.0, y=0.0),
        },
        @moui.Effect::none(),
      )
    ReadStateWriteSucceeded =>
      (
        { ..model, status: ReadStateSaved(model.read_ids.length()), },
        @moui.Effect::none(),
      )
    ReadStateWriteFailed(message) =>
      ({ ..model, status: ReadStateSaveFailed(message), }, @moui.Effect::none())
    ReadStateWriteCancelled =>
      ({ ..model, status: ReadStateSaveCancelled, }, @moui.Effect::none())
    ToggleTheme => {
      let dark = !model.dark
      ({ ..model, dark, status: ThemeChanged(dark), }, @moui.Effect::none())
    }
    ToggleLocale => {
      let locale = if model.locale == "en-US" { "zh-CN" } else { "en-US" }
      (
        { ..model, locale, status: LocaleChanged(locale), },
        @moui.Effect::none(),
      )
    }
    ArticleScrolled(offset) =>
      ({ ..model, article_offset: offset, }, @moui.Effect::none())
    FeedsScrolled(offset) =>
      ({ ..model, feeds_offset: offset, }, @moui.Effect::none())
    DetailScrolled(offset) =>
      ({ ..model, detail_offset: offset, }, @moui.Effect::none())
  }
}

///|
fn catalog() -> @i18n.Catalog {
  @i18n.Catalog::from_entries([
    @i18n.Message::new(locale="en-US", key="app.title", value="MoReader"),
    @i18n.Message::new(
      locale="en-US",
      key="app.tagline",
      value="Local-first RSS reading · offline sample",
    ),
    @i18n.Message::new(locale="zh-CN", key="app.title", value="MoReader"),
    @i18n.Message::new(
      locale="zh-CN",
      key="app.tagline",
      value="本地优先 RSS 阅读 · 离线示例",
    ),
    @i18n.Message::new(locale="en-US", key="theme.toDark", value="Dark mode"),
    @i18n.Message::new(locale="en-US", key="theme.toLight", value="Light mode"),
    @i18n.Message::new(locale="zh-CN", key="theme.toDark", value="深色模式"),
    @i18n.Message::new(
      locale="zh-CN",
      key="theme.toLight",
      value="浅色模式",
    ),
    @i18n.Message::new(locale="en-US", key="locale.toZh", value="中文"),
    @i18n.Message::new(locale="en-US", key="locale.toEn", value="English"),
    @i18n.Message::new(locale="zh-CN", key="locale.toZh", value="中文"),
    @i18n.Message::new(locale="zh-CN", key="locale.toEn", value="English"),
    @i18n.Message::new(
      locale="en-US",
      key="import.label",
      value="Local OPML path",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="import.label",
      value="本地 OPML 路径",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="import.placeholder",
      value="fixtures/sample.opml",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="import.placeholder",
      value="fixtures/sample.opml",
    ),
    @i18n.Message::new(locale="en-US", key="import.button", value="Import OPML"),
    @i18n.Message::new(locale="zh-CN", key="import.button", value="导入 OPML"),
    @i18n.Message::new(
      locale="en-US",
      key="search.placeholder",
      value="Search article titles",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="search.placeholder",
      value="搜索文章标题",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="search.summary",
      value="{visible} of {total} articles",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="search.summary",
      value="{visible} / {total} 篇文章",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="feeds.heading",
      value="Subscriptions ({count})",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="feeds.heading",
      value="订阅 ({count})",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="articles.heading",
      value="Offline articles ({count})",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="articles.heading",
      value="离线文章 ({count})",
    ),
    @i18n.Message::new(locale="en-US", key="article.read", value="Read"),
    @i18n.Message::new(locale="zh-CN", key="article.read", value="已读"),
    @i18n.Message::new(locale="en-US", key="article.unread", value="Unread"),
    @i18n.Message::new(locale="zh-CN", key="article.unread", value="未读"),
    @i18n.Message::new(
      locale="en-US",
      key="articles.empty",
      value="No offline articles match this title search.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="articles.empty",
      value="没有符合当前标题搜索的离线文章。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="detail.choose",
      value="Choose an article",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="detail.choose",
      value="选择一篇文章",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="detail.prompt",
      value="Select an article on the left to render its Markdown body offline.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="detail.prompt",
      value="从左侧选择文章，在离线状态下渲染 Markdown 正文。",
    ),
    @i18n.Message::new(locale="en-US", key="detail.back", value="Back to list"),
    @i18n.Message::new(locale="zh-CN", key="detail.back", value="返回列表"),
    @i18n.Message::new(
      locale="en-US",
      key="detail.meta",
      value="{feed} · {published} · {state}",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="detail.meta",
      value="{feed} · {published} · {state}",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="footer.paths",
      value="Offline fixture: fixtures/sample_feed.json · Read state: moreader-read-state.txt",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="footer.paths",
      value="离线数据：fixtures/sample_feed.json · 已读状态：moreader-read-state.txt",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.ready",
      value="Offline reader ready · {articles} embedded articles",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.ready",
      value="离线阅读器就绪 · {articles} 篇内置文章",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.articlesLoaded",
      value="Loaded {articles} offline articles from fixtures/sample_feed.json.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.articlesLoaded",
      value="已从 fixtures/sample_feed.json 加载 {articles} 篇离线文章。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.articlesFallback",
      value="Fixture unavailable ({message}); embedded articles remain active.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.articlesFallback",
      value="无法读取离线样本（{message}），继续使用内置文章。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.opmlImporting",
      value="Importing OPML from local storage…",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.opmlImporting",
      value="正在从本地存储导入 OPML…",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.opmlLoaded",
      value="Imported {feeds} feeds. URLs are stored as metadata and never fetched.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.opmlLoaded",
      value="已导入 {feeds} 个订阅。URL 仅作为元数据保存，不会发起拉取。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.opmlFailed",
      value="OPML import failed: {message}",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.opmlFailed",
      value="OPML 导入失败：{message}",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.opmlEmptyPath",
      value="Enter an OPML path first.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.opmlEmptyPath",
      value="请先输入 OPML 文件路径。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.opmlCancelled",
      value="OPML import cancelled.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.opmlCancelled",
      value="已取消 OPML 导入。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.articleOpened",
      value="Opened “{title}”.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.articleOpened",
      value="已打开《{title}》。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.backToList",
      value="Back to the offline article list.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.backToList",
      value="已返回离线文章列表。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateLoaded",
      value="Restored {count} read articles from local storage.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateLoaded",
      value="已从本地存储恢复 {count} 篇已读文章。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateMissing",
      value="No saved read state yet; a local file will be created on open.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateMissing",
      value="尚无已读记录；打开文章时会创建本地状态文件。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateReadFailed",
      value="Could not read local state: {message}",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateReadFailed",
      value="无法读取本地状态：{message}",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateSaved",
      value="Saved {count} read articles to moreader-read-state.txt.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateSaved",
      value="已将 {count} 篇已读文章写入 moreader-read-state.txt。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateSaveFailed",
      value="Could not save read state: {message}",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateSaveFailed",
      value="无法保存已读状态：{message}",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.readStateSaveCancelled",
      value="Saving local read state was cancelled.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.readStateSaveCancelled",
      value="保存本地已读状态被取消。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.themeDark",
      value="Dark theme enabled.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.themeDark",
      value="已启用深色主题。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.themeLight",
      value="Light theme enabled.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.themeLight",
      value="已启用浅色主题。",
    ),
    @i18n.Message::new(
      locale="en-US",
      key="status.localeChanged",
      value="Interface language: {language}.",
    ),
    @i18n.Message::new(
      locale="zh-CN",
      key="status.localeChanged",
      value="界面语言：{language}。",
    ),
  ])
}

///|
fn translator_for(model : Model) -> @i18n.Translator {
  let default_locale = @i18n.Locale::parse("en-US").unwrap()
  let locale = @i18n.Locale::parse(model.locale).unwrap_or(default_locale)
  @i18n.Translator::new(catalog=catalog(), locale~, default_locale~)
}

///|
fn tr(
  model : Model,
  key : String,
  values~ : Array[(String, String)] = [],
) -> String {
  translator_for(model).translate(key, values~)
}

///|
fn theme_for(model : Model) -> @core.Theme {
  if model.dark {
    @style.desktop_dark_theme()
  } else {
    @style.desktop_light_theme()
  }
}

///|
fn status_message(model : Model) -> String {
  match model.status {
    Ready =>
      tr(model, "status.ready", values=[
        ("articles", model.articles.length().to_string()),
      ])
    ArticlesLoaded(count) =>
      tr(model, "status.articlesLoaded", values=[
        ("articles", count.to_string()),
      ])
    ArticlesFallback(message) =>
      tr(model, "status.articlesFallback", values=[("message", message)])
    OpmlImporting => tr(model, "status.opmlImporting")
    OpmlLoaded(count) =>
      tr(model, "status.opmlLoaded", values=[("feeds", count.to_string())])
    OpmlFailed(message) =>
      tr(model, "status.opmlFailed", values=[("message", message)])
    OpmlEmptyPath => tr(model, "status.opmlEmptyPath")
    OpmlCancelled => tr(model, "status.opmlCancelled")
    ArticleOpened(title) =>
      tr(model, "status.articleOpened", values=[("title", title)])
    BackToList => tr(model, "status.backToList")
    ReadStateLoaded(count) =>
      tr(model, "status.readStateLoaded", values=[("count", count.to_string())])
    ReadStateMissing => tr(model, "status.readStateMissing")
    ReadStateReadFailed(message) =>
      tr(model, "status.readStateReadFailed", values=[("message", message)])
    ReadStateSaved(count) =>
      tr(model, "status.readStateSaved", values=[("count", count.to_string())])
    ReadStateSaveFailed(message) =>
      tr(model, "status.readStateSaveFailed", values=[("message", message)])
    ReadStateSaveCancelled => tr(model, "status.readStateSaveCancelled")
    ThemeChanged(true) => tr(model, "status.themeDark")
    ThemeChanged(false) => tr(model, "status.themeLight")
    LocaleChanged(locale) =>
      tr(model, "status.localeChanged", values=[
        ("language", if locale == "zh-CN" { "中文" } else { "English" }),
      ])
  }
}

///|
fn feed_row(feed : Feed, theme : @core.Theme) -> @moui.View[Msg] {
  column(
    [
      text(
        feed.title,
        role=@style.TextRole::Control,
        theme~,
        width=316.0,
        ellipsis=true,
      ),
      text(
        feed.xml_url,
        role=@style.TextRole::Caption,
        theme~,
        width=316.0,
        ellipsis=true,
      ),
    ],
    spacing=2.0,
  )
}

///|
fn article_row(
  model : Model,
  article : Article,
  theme : @core.Theme,
) -> @moui.View[Msg] {
  let is_read = model.read_ids.contains(article.id)
  let is_selected = match model.selected_id {
    Some(id) => id == article.id
    None => false
  }
  let state = if is_read {
    tr(model, "article.read")
  } else {
    tr(model, "article.unread")
  }
  container(
    column(
      [
        text(
          article.title,
          role=@style.TextRole::Control,
          theme~,
          width=310.0,
          ellipsis=true,
        ),
        text(
          tr(model, "detail.meta", values=[
            ("feed", article.feed),
            ("published", article.published),
            ("state", state),
          ]),
          role=@style.TextRole::Caption,
          theme~,
          width=310.0,
          ellipsis=true,
        ),
      ],
      spacing=2.0,
    ),
    width=336.0,
    height=68.0,
    padding=10.0,
    theme~,
    fill=true,
  )
  .semantic_id("article." + article.id)
  .semantics_role(@core.SemanticsRole::ListItem)
  .semantics_selected(selected=is_selected)
  .semantics_description(article.title + " · " + state)
  .on_tap(OpenArticle(article.id))
}

///|
fn feeds_panel(model : Model, theme : @core.Theme) -> @moui.View[Msg] {
  let rows : Array[@moui.View[Msg]] = model.feeds.map(feed => {
    feed_row(feed, theme)
  })
  scroll_view(
    column(rows, spacing=6.0),
    width=336.0,
    height=108.0,
    offset=model.feeds_offset,
    on_scroll=Some(fn(point) { Msg::FeedsScrolled(point) }),
  )
  .semantic_id("moreader.feeds")
  .semantics_role(@core.SemanticsRole::List)
  .semantics_description(
    tr(model, "feeds.heading", values=[
      ("count", model.feeds.length().to_string()),
    ]),
  )
  .merge_descendant_semantics()
}

///|
fn article_panel(
  model : Model,
  visible : Array[Article],
  theme : @core.Theme,
) -> @moui.View[Msg] {
  let empty = column(
    [
      text(
        tr(model, "articles.empty"),
        role=@style.TextRole::Caption,
        theme~,
        width=316.0,
        wrap=true,
      ),
    ],
    spacing=8.0,
  ).semantic_id("moreader.empty")
  let list = virtual_list(
      visible,
      article => article.id,
      article => article_row(model, article, theme),
      item_height=68.0,
      viewport_height=270.0,
      spacing=6.0,
      overscan=1,
      empty=Some(empty),
      offset=model.article_offset,
      on_scroll=fn(point) { Msg::ArticleScrolled(point) },
    )
    .semantic_id("moreader.articles")
    .semantics_role(@core.SemanticsRole::List)
    .semantics_description(
      tr(model, "articles.heading", values=[
        ("count", visible.length().to_string()),
      ]),
    )
  frame(list, width=336.0, height=270.0)
}

///|
fn empty_detail(model : Model, theme : @core.Theme) -> @moui.View[Msg] {
  container(
    column(
      [
        text(tr(model, "detail.choose"), role=@style.TextRole::Headline, theme~),
        text(
          tr(model, "detail.prompt"),
          role=@style.TextRole::Caption,
          theme~,
          width=620.0,
          wrap=true,
        ),
      ],
      spacing=10.0,
    ),
    width=668.0,
    height=470.0,
    padding=12.0,
    theme~,
    fill=true,
  )
  .semantic_id("moreader.detail")
  .semantics_description(tr(model, "detail.prompt"))
}

///|
fn selected_detail(
  model : Model,
  article : Article,
  theme : @core.Theme,
) -> @moui.View[Msg] {
  let is_read = model.read_ids.contains(article.id)
  let state = if is_read {
    tr(model, "article.read")
  } else {
    tr(model, "article.unread")
  }
  let palette = if model.dark {
    Some(@richtext.MarkdownRichTextPalette::dark())
  } else {
    Some(@richtext.MarkdownRichTextPalette::light())
  }
  let viewer = @richtext.markdown_viewer(
      source=article.body,
      size=@core.Size::new(width=644.0, height=0.0),
      font=@core.FontSpec::new(size=14.5),
      palette~,
      foreground=theme.palette.foreground,
      background=@core.Brush::solid(theme.palette.surface),
      corner_radius=8.0,
      visible_scroll_y=model.detail_offset.y,
      visible_viewport_height=310.0,
      key=Some("moreader.markdown." + article.id),
    )
    .semantic_id("moreader.article.body")
    .semantics_description(article.body)
  container(
    column(
      [
        row(
          [
            button(
              tr(model, "detail.back"),
              on_click=Msg::BackToList,
              variant=@style.ButtonVariant::Ghost,
              theme~,
            ).semantic_id("moreader.back"),
            text(
              tr(model, "detail.meta", values=[
                ("feed", article.feed),
                ("published", article.published),
                ("state", state),
              ]),
              role=@style.TextRole::Caption,
              theme~,
              width=530.0,
              ellipsis=true,
            ).semantic_id("moreader.article.meta"),
          ],
          spacing=12.0,
          align=@style.CrossAlign::Center,
        ),
        text(
          article.title,
          role=@style.TextRole::Headline,
          theme~,
          width=644.0,
          ellipsis=true,
        ).semantic_id("moreader.article.title"),
        divider(theme~),
        scroll_view(
          viewer,
          width=644.0,
          height=310.0,
          offset=model.detail_offset,
          on_scroll=Some(fn(point) { Msg::DetailScrolled(point) }),
          shows_indicator=true,
        ),
      ],
      spacing=8.0,
    ),
    width=668.0,
    height=470.0,
    padding=12.0,
    theme~,
    fill=true,
  ).semantic_id("moreader.detail")
}

///|
pub fn view(model : Model) -> @moui.View[Msg] {
  let theme = theme_for(model)
  let visible = filtered_articles(model)
  let theme_label = if model.dark {
    tr(model, "theme.toLight")
  } else {
    tr(model, "theme.toDark")
  }
  let locale_label = if model.locale == "zh-CN" {
    tr(model, "locale.toEn")
  } else {
    tr(model, "locale.toZh")
  }
  let feed_rows = feeds_panel(model, theme)
  let article_rows = article_panel(model, visible, theme)
  let left = container(
    column(
      [
        text(
          tr(model, "feeds.heading", values=[
            ("count", model.feeds.length().to_string()),
          ]),
          role=@style.TextRole::Label,
          theme~,
        ),
        feed_rows,
        divider(theme~),
        text(
          tr(model, "articles.heading", values=[
            ("count", visible.length().to_string()),
          ]),
          role=@style.TextRole::Label,
          theme~,
        ),
        article_rows,
      ],
      spacing=8.0,
    ),
    width=360.0,
    height=470.0,
    padding=12.0,
    theme~,
    fill=true,
  )
  let detail = match selected_article(model) {
    Some(article) => selected_detail(model, article, theme)
    None => empty_detail(model, theme)
  }
  let header = row(
    [
      column(
        [
          text(tr(model, "app.title"), role=@style.TextRole::Title, theme~).semantic_id(
            "moreader.title",
          ),
          text(tr(model, "app.tagline"), role=@style.TextRole::Caption, theme~),
        ],
        spacing=2.0,
      ).expanded(),
      button(
        theme_label,
        on_click=ToggleTheme,
        variant=@style.ButtonVariant::Tonal,
        theme~,
      ).semantic_id("moreader.theme"),
      button(
        locale_label,
        on_click=ToggleLocale,
        variant=@style.ButtonVariant::Outline,
        theme~,
      ).semantic_id("moreader.locale"),
    ],
    spacing=10.0,
    align=@style.CrossAlign::Center,
  )
  let import_row = container(
    row(
      [
        text(
          tr(model, "import.label"),
          role=@style.TextRole::Label,
          theme~,
          width=150.0,
        ),
        text_field(
          model.import_path,
          on_input=fn(value) { Msg::ImportPathChanged(value) },
          on_submit=Some(Msg::ImportRequested),
          key="moreader.import.path",
          placeholder=tr(model, "import.placeholder"),
          theme~,
          width=360.0,
          height=44.0,
        )
        .semantic_id("moreader.import.path")
        .semantics_description(tr(model, "import.label")),
        button(
          tr(model, "import.button"),
          on_click=ImportRequested,
          variant=@style.ButtonVariant::Primary,
          theme~,
        ).semantic_id("moreader.import"),
      ],
      spacing=10.0,
      align=@style.CrossAlign::Center,
    ),
    width=1040.0,
    height=58.0,
    padding=8.0,
    theme~,
    fill=true,
  )
  let search_row = row(
    [
      searchbar(
        query=model.query,
        on_input=fn(value) { Msg::QueryChanged(value) },
        placeholder=tr(model, "search.placeholder"),
        theme~,
        on_clear=Some(QueryChanged("")),
      ).semantic_id("moreader.search"),
      text(
        tr(model, "search.summary", values=[
          ("visible", visible.length().to_string()),
          ("total", model.articles.length().to_string()),
        ]),
        role=@style.TextRole::Caption,
        theme~,
        width=240.0,
      ).semantic_id("moreader.results"),
    ],
    spacing=12.0,
    align=@style.CrossAlign::Center,
  )
  let main = row([left, detail], spacing=12.0, align=@style.CrossAlign::Start)
  let footer = column(
    [
      text(
        status_message(model),
        role=@style.TextRole::Caption,
        theme~,
        width=1040.0,
        ellipsis=true,
      )
      .semantic_id("moreader.status")
      .semantics_role(@core.SemanticsRole::Status)
      .semantics_live(@core.SemanticsLive::Polite, live_atomic=true),
      text(
        tr(model, "footer.paths"),
        role=@style.TextRole::Caption,
        theme~,
        width=1040.0,
        ellipsis=true,
      ).semantic_id("moreader.paths"),
    ],
    spacing=2.0,
  )
  container(
    column([header, import_row, search_row, main, footer], spacing=8.0),
    width=1080.0,
    height=720.0,
    padding=20.0,
    theme~,
    fill=true,
  )
}

///|
pub fn program_with_environment(
  environment : @services.AppEnvironment,
) -> @moui.Program[Model, Msg] {
  @moui.Program::new_with_environment(
    init=fn() { init_model(environment) },
    update=fn(model, msg) { update(model, msg, environment) },
    view=fn(model, _runtime_environment) { view(model) },
  )
}

///|
pub fn program() -> @moui.Program[Model, Msg] {
  let fake = @services.FakeAppServices::new()
  fake.set_text_file(ARTICLE_FIXTURE_PATH, EMBEDDED_FEED_JSON)
  fake.set_text_file(DEFAULT_IMPORT_PATH, EMBEDDED_OPML)
  fake.set_text_file(READ_STATE_PATH, EMBEDDED_READ_STATE)
  program_with_environment(
    @services.AppEnvironment::new(services=fake.services()),
  )
}
