///|
const TEST_FEED_JSON : String = "{\"articles\":[" +
  "{\"id\":\"a1\",\"title\":\"Alpha offline\",\"feed\":\"Feed One\",\"published\":\"2026-12-20\",\"body\":\"# Alpha\\n\\nBody text.\"}" +
  ",{\"id\":\"a2\",\"title\":\"中文测试\",\"feed\":\"Feed Two\",\"published\":\"2026-12-19\",\"body\":\"# 中文\\n\\n本地正文。\"}" +
  "]}"

///|
const TEST_OPML : String = "<opml version=\"2.0\"><body>" +
  "<outline text=\"Folder\"><outline text=\"A &amp; B\" xmlUrl=\"https://example.invalid/a.xml\"></outline></outline>" +
  "<outline text=\"Fallback\" title=\"Chosen Title\" xmlUrl=\"https://example.invalid/b.xml\"/>" +
  "<outline title=\"Untitled feed\" xmlUrl=\"https://example.invalid/c.xml\"/>" +
  "</body></opml>"

///|
fn drain_effect(effect : @core.Effect[@app.Msg]) -> Array[@app.Msg] {
  let messages : Array[@app.Msg] = []
  effect.runtime_visit(
    msg => messages.push(msg),
    run => run(msg => messages.push(msg)),
    (_descriptor, run) => run(msg => messages.push(msg)),
    (_descriptor, start) => ignore(start(msg => messages.push(msg))),
  )
  messages
}

///|
fn empty_environment() -> @services.AppEnvironment {
  let fake = @services.FakeAppServices::new()
  @services.AppEnvironment::new(services=fake.services())
}

///|
fn seeded_environment(
  read_state~ : String? = None,
) -> (@services.FakeAppServices, @services.AppEnvironment) {
  let fake = @services.FakeAppServices::new()
  fake.set_text_file("fixtures/sample_feed.json", TEST_FEED_JSON)
  fake.set_text_file("fixtures/sample.opml", TEST_OPML)
  match read_state {
    Some(text) => fake.set_text_file("moreader-read-state.txt", text)
    None => ()
  }
  (fake, @services.AppEnvironment::new(services=fake.services()))
}

///|
test "OPML parser reads feed outlines and decodes entities" {
  let feeds = match @app.parse_opml(TEST_OPML) {
    Ok(feeds) => feeds
    Err(message) => fail("expected OPML parse to succeed: " + message)
  }
  assert_eq(feeds.length(), 3)
  assert_eq(feeds[0].title, "A & B")
  assert_eq(feeds[0].xml_url, "https://example.invalid/a.xml")
  assert_eq(feeds[1].title, "Chosen Title")
  assert_eq(feeds[1].xml_url, "https://example.invalid/b.xml")
  assert_eq(feeds[2].title, "Untitled feed")
  assert_eq(feeds[2].xml_url, "https://example.invalid/c.xml")
}

///|
test "OPML parser rejects invalid XML and folders-only documents" {
  match @app.parse_opml("<opml><body>") {
    Err(message) => assert_eq(message, "invalid OPML XML")
    Ok(_) => fail("expected malformed OPML XML to fail")
  }
  match
    @app.parse_opml("<opml><body><outline text=\"Folder\"/></body></opml>") {
    Err(message) => assert_eq(message, "OPML contains no feed outlines")
    Ok(_) => fail("expected folder-only OPML to fail")
  }
}

///|
test "feed JSON parser reads article fields" {
  let articles = match @app.parse_feed_json(TEST_FEED_JSON) {
    Ok(articles) => articles
    Err(message) => fail("expected feed JSON parse to succeed: " + message)
  }
  assert_eq(articles.length(), 2)
  assert_eq(articles[0].id, "a1")
  assert_eq(articles[0].title, "Alpha offline")
  assert_eq(articles[0].feed, "Feed One")
  assert_eq(articles[0].published, "2026-12-20")
  assert_eq(articles[0].body, "# Alpha\n\nBody text.")
  assert_eq(articles[1].title, "中文测试")
}

///|
test "feed JSON parser reports malformed and incomplete documents" {
  match @app.parse_feed_json("{\"articles\":[") {
    Err(message) => assert_eq(message, "invalid feed JSON")
    Ok(_) => fail("expected malformed JSON to fail")
  }
  match @app.parse_feed_json("[]") {
    Err(message) => assert_eq(message, "feed JSON root must be an object")
    Ok(_) => fail("expected non-object root to fail")
  }
  match @app.parse_feed_json("{}") {
    Err(message) => assert_eq(message, "feed JSON is missing 'articles'")
    Ok(_) => fail("expected missing articles to fail")
  }
  match @app.parse_feed_json("{\"articles\":\"bad\"}") {
    Err(message) => assert_eq(message, "feed JSON 'articles' must be an array")
    Ok(_) => fail("expected non-array articles to fail")
  }
  match @app.parse_feed_json("{\"articles\":[]}") {
    Err(message) => assert_eq(message, "feed JSON contains no articles")
    Ok(_) => fail("expected empty articles array to fail")
  }
  match
    @app.parse_feed_json(
      "{\"articles\":[{\"id\":\"a1\",\"title\":\"T\",\"feed\":\"F\",\"published\":\"P\"}]}",
    ) {
    Err(message) => assert_eq(message, "article is missing field 'body'")
    Ok(_) => fail("expected missing body to fail")
  }
  match
    @app.parse_feed_json(
      "{\"articles\":[{\"id\":\"a1\",\"title\":\"T\",\"feed\":\"F\",\"published\":\"P\",\"body\":42}]}",
    ) {
    Err(message) => assert_eq(message, "article field 'body' must be a string")
    Ok(_) => fail("expected non-string body to fail")
  }
}

///|
test "read state parser trims deduplicates and serializes" {
  let ids = @app.parse_read_state("  offline-1 \n\n offline-2 \noffline-1\n")
  assert_eq(ids, ["offline-1", "offline-2"])
  assert_eq(@app.serialize_read_state(ids), "offline-1\noffline-2\n")
}

///|
test "title search is trimmed case-insensitive and preserves or clears selection" {
  let environment = empty_environment()
  let model = @app.Model::new()
  let (opened, open_effect) = @app.update(
    model,
    @app.Msg::OpenArticle("offline-2"),
    environment,
  )
  ignore(drain_effect(open_effect))
  assert_eq(opened.selected_id, Some("offline-2"))

  let (kept, effect) = @app.update(
    opened,
    @app.Msg::QueryChanged("  OFFLINE  "),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(kept.selected_id, Some("offline-2"))

  let (chinese, effect) = @app.update(
    kept,
    @app.Msg::QueryChanged(" 中文 "),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(chinese.selected_id, None)
  let chinese_results = @app.filtered_articles(chinese)
  assert_eq(chinese_results.length(), 1)
  assert_eq(chinese_results[0].id, "offline-3")

  let (none_match, effect) = @app.update(
    chinese,
    @app.Msg::QueryChanged("no such title"),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(@app.filtered_articles(none_match).length(), 0)

  let (cleared, effect) = @app.update(
    none_match,
    @app.Msg::QueryChanged(""),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(@app.filtered_articles(cleared).length(), 4)
}

///|
test "theme and locale toggles update model state" {
  let environment = empty_environment()
  let model = @app.Model::new()
  let (dark, effect) = @app.update(model, @app.Msg::ToggleTheme, environment)
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(dark.dark, true)
  match dark.status {
    @app.Status::ThemeChanged(true) => ()
    _ => fail("expected dark theme status")
  }
  let (localized, effect) = @app.update(
    dark,
    @app.Msg::ToggleLocale,
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(localized.locale, "zh-CN")
  match localized.status {
    @app.Status::LocaleChanged("zh-CN") => ()
    _ => fail("expected Chinese locale status")
  }
  let (light, effect) = @app.update(
    localized,
    @app.Msg::ToggleTheme,
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(light.dark, false)
}

///|
test "program init and OPML import read local files through services" {
  let (fake, environment) = seeded_environment(read_state=Some("offline-4\n"))
  let program = @app.program_with_environment(environment)
  let (initial, init_effect) = program.runtime_init()
  let init_messages = drain_effect(init_effect)
  assert_eq(init_messages.length(), 2)
  let mut model = initial
  for message in init_messages {
    let (next, effect) = @app.update(model, message, environment)
    assert_eq(drain_effect(effect).length(), 0)
    model = next
  }
  assert_eq(model.articles.length(), 2)
  assert_eq(model.read_ids, ["offline-4"])

  let (importing, import_effect) = @app.update(
    model,
    @app.Msg::ImportRequested,
    environment,
  )
  match importing.status {
    @app.Status::OpmlImporting => ()
    _ => fail("expected importing status")
  }
  let import_messages = drain_effect(import_effect)
  assert_eq(import_messages.length(), 1)
  let (imported, effect) = @app.update(
    importing,
    import_messages[0],
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  assert_eq(imported.feeds.length(), 3)
  match imported.status {
    @app.Status::OpmlLoaded(3) => ()
    _ => fail("expected three imported feeds")
  }
  assert_eq(fake.calls(), [
    "file:read-text:fixtures/sample_feed.json", "file:read-text:moreader-read-state.txt",
    "file:read-text:fixtures/sample.opml",
  ])
}

///|
test "OPML import handles empty path and missing local file" {
  let (fake, environment) = seeded_environment()
  let (empty_model, set_effect) = @app.update(
    @app.Model::new(),
    @app.Msg::ImportPathChanged("  "),
    environment,
  )
  assert_eq(drain_effect(set_effect).length(), 0)
  let (empty_path, effect) = @app.update(
    empty_model,
    @app.Msg::ImportRequested,
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  match empty_path.status {
    @app.Status::OpmlEmptyPath => ()
    _ => fail("expected empty path status")
  }
  assert_eq(fake.calls().length(), 0)

  let (missing_model, set_effect) = @app.update(
    @app.Model::new(),
    @app.Msg::ImportPathChanged("missing.opml"),
    environment,
  )
  assert_eq(drain_effect(set_effect).length(), 0)
  let (requested, effect) = @app.update(
    missing_model,
    @app.Msg::ImportRequested,
    environment,
  )
  let messages = drain_effect(effect)
  assert_eq(messages.length(), 1)
  let (failed, effect) = @app.update(requested, messages[0], environment)
  assert_eq(drain_effect(effect).length(), 0)
  match failed.status {
    @app.Status::OpmlFailed("missing.opml") => ()
    _ => fail("expected missing OPML file status")
  }
}

///|
test "opening an unread article persists read state through fake file services" {
  let (fake, environment) = seeded_environment(read_state=Some("offline-4\n"))
  let (with_articles, effect) = @app.update(
    @app.Model::new(),
    @app.Msg::ArticleFixtureLoaded(TEST_FEED_JSON),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  let (initial, effect) = @app.update(
    with_articles,
    @app.Msg::ReadStateLoaded("offline-4\n"),
    environment,
  )
  assert_eq(drain_effect(effect).length(), 0)
  let (opened, write_effect) = @app.update(
    initial,
    @app.Msg::OpenArticle("a1"),
    environment,
  )
  assert_eq(opened.read_ids, ["offline-4", "a1"])
  assert_eq(opened.selected_id, Some("a1"))
  let write_messages = drain_effect(write_effect)
  assert_eq(write_messages.length(), 1)
  let (saved, effect) = @app.update(opened, write_messages[0], environment)
  assert_eq(drain_effect(effect).length(), 0)
  match saved.status {
    @app.Status::ReadStateSaved(2) => ()
    _ => fail("expected two saved read articles")
  }
  assert_eq(fake.calls(), ["file:write-text:moreader-read-state.txt"])

  let persisted : Ref[String] = Ref("")
  ignore(
    fake
    .services()
    .files()
    .read_text("moreader-read-state.txt")
    .start(result => {
      match result {
        @services.Success(text) => persisted.val = text
        _ => ()
      }
    }),
  )
  assert_eq(persisted.val, "offline-4\na1\n")

  let (already_open, no_effect) = @app.update(
    saved,
    @app.Msg::OpenArticle("a1"),
    environment,
  )
  assert_eq(drain_effect(no_effect).length(), 0)
  assert_eq(already_open.read_ids, ["offline-4", "a1"])
  assert_eq(fake.calls().length(), 2)
}
