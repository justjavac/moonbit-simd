///|
let toolkit_lexicon : @toolkit.Lexicon = @toolkit.LexiconBuilder::new().build()

///|
let toolkit_options : @toolkit.ConvertOptions = @toolkit.default_convert_options()

///|
fn convert_ours(text : String) -> Int32 {
  @mine.pinyin(text).length()
}

///|
fn convert_walkzzz(text : String) -> Int32 {
  @walkzzz.PinyinHelper::convert_to_pinyin_string(text, " ").length() catch {
    _ => 0
  }
}

///|
fn convert_toolkit(text : String) -> Int32 {
  match @toolkit.convert_text(text, toolkit_lexicon, toolkit_options) {
    Ok(result) => result.rendered().length()
    Err(_) => 0
  }
}

///|
fn convert_text(implementation : String, text : String) -> Int32 {
  match implementation {
    "justjavac" => convert_ours(text)
    "walkzzz" => convert_walkzzz(text)
    "toolkit" => convert_toolkit(text)
    _ => abort("Unknown pinyin implementation: " + implementation)
  }
}

///|
fn convert_chunks(implementation : String, chunks : Array[String]) -> Int32 {
  let mut total = 0
  for chunk in chunks {
    total += convert_text(implementation, chunk)
  }
  total
}

///|
fn chunk_chars(chunks : Array[String]) -> Int32 {
  let mut total = 0
  for chunk in chunks {
    total += chunk.length()
  }
  total
}

///|
let single_chars : Array[Char] = single_char_corpus.to_array()

///|
fn readings(implementation : String, chars : Array[Char]) -> Int32 {
  let mut total = 0
  for c in chars {
    match implementation {
      "justjavac" => total += @mine.char_pinyins(c).length()
      "walkzzz" =>
        total += @walkzzz.PinyinHelper::convert_to_pinyin_array(c).length()
      "toolkit" =>
        match @toolkit.lookup_readings(c.to_int()) {
          Some(rs) => total += rs.readings().length()
          None => ()
        }
      _ => abort("Unknown pinyin implementation: " + implementation)
    }
  }
  total
}

///|
/// Checks the prepared corpora and that every adapter converts representative input.
test "pinyin adapters convert representative text" {
  let sample = "重庆银行行长说：音乐很好听。"
  assert_eq(
    @mine.pinyin(sample),
    "chóng qìng yín háng háng zhǎng shuō：yīn yuè hěn hǎo tīng。",
  )
  assert_eq(chunk_chars(prose_bench), 50000)
  assert_eq(chunk_chars(phrase_bench), 191171)
  assert_eq(chunk_chars(single_bench), 62096)
  assert_eq(chunk_chars(mixed_bench), 30000)
  assert_eq(single_chars.length(), 44440)
  for implementation in ["justjavac", "walkzzz", "toolkit"] {
    assert_true(convert_chunks(implementation, prose_bench) > 0)
    assert_true(readings(implementation, single_chars[:64].to_owned()) > 0)
  }
}

///|
/// Measures chunked conversion, per-character readings, and single-call scaling.
test "bench pinyin conversions" (bench : @bench.T) {
  let reversed = @env.get_env_var("PINYIN_BENCHMARK_REVERSE") == Some("1")
  let cases : Array[(String, () -> Int32)] = []
  for
    (workload, chunks, chars) in [
      ("prose", prose_bench, 50000),
      ("phrase", phrase_bench, 191171),
      ("single", single_bench, 62096),
      ("mixed", mixed_bench, 30000),
    ] {
    for implementation in ["justjavac", "walkzzz", "toolkit"] {
      cases.push(
        (
          "\{workload}:\{implementation}:\{chars}:0",
          fn() { convert_chunks(implementation, chunks) },
        ),
      )
    }
  }
  for implementation in ["justjavac", "walkzzz", "toolkit"] {
    cases.push(
      (
        "readings:\{implementation}:44440:0",
        fn() { readings(implementation, single_chars) },
      ),
    )
  }
  for len in [1000, 2000, 4000, 8000] {
    let text = prose_text[:len].to_owned()
    for implementation in ["justjavac", "walkzzz", "toolkit"] {
      cases.push(
        (
          "scale-\{len}:\{implementation}:\{len}:0",
          fn() { convert_text(implementation, text) },
        ),
      )
    }
  }
  for i = 0; i < cases.length(); i = i + 1 {
    let index = if reversed { cases.length() - i - 1 } else { i }
    let (name, run) = cases[index]
    bench.bench(name~, () => bench.keep(run()))
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
