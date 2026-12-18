///|
fn measure_trial(iters : Int, f : () -> Int) -> (Double, Int) {
  let start = @bench.monotonic_clock_start()
  let mut total = 0
  for _ in 0..<iters {
    total += f()
  }
  let us = @bench.monotonic_clock_end(start)
  (us, total)
}

///|
/// Warm up once, then run three timed trials and keep the fastest one.
fn measure(iters : Int, f : () -> Int) -> (Double, Int) {
  let mut checksum = f()
  let mut best_us = -1.0
  for _ in 0..<3 {
    let (us, ck) = measure_trial(iters, f)
    if best_us < 0.0 || us < best_us {
      best_us = us
    }
    checksum += ck
  }
  (best_us, checksum)
}

///|
fn report(
  kind : String,
  case : String,
  lib : String,
  chars : Int,
  iters : Int,
  us : Double,
  checksum : Int,
) -> Unit {
  let ns_per_char = us * 1000.0 / (chars.to_double() * iters.to_double())
  let mchars_per_s = chars.to_double() * iters.to_double() / us
  println(
    "\{kind}|\{case}|\{lib}|chars=\{chars}|iters=\{iters}|us=\{us}|ns_per_char=\{ns_per_char}|mchars_per_s=\{mchars_per_s}|checksum=\{checksum}",
  )
}

///|
let toolkit_lexicon : @toolkit.Lexicon = @toolkit.LexiconBuilder::new().build()

///|
let toolkit_options : @toolkit.ConvertOptions = @toolkit.default_convert_options()

///|
fn convert_mine(text : String) -> Int {
  @mine.pinyin(text).length()
}

///|
fn convert_walkzzz(text : String) -> Int {
  try {
    @walkzzz.PinyinHelper::convert_to_pinyin_string(text, " ").length()
  } catch {
    _ => 0
  }
}

///|
fn convert_toolkit(text : String) -> Int {
  match @toolkit.convert_text(text, toolkit_lexicon, toolkit_options) {
    Ok(result) => result.rendered().length()
    Err(_) => 0
  }
}

///|
fn convert_mine_chunks(chunks : Array[String]) -> Int {
  let mut sum = 0
  for chunk in chunks {
    sum += convert_mine(chunk)
  }
  sum
}

///|
fn convert_walkzzz_chunks(chunks : Array[String]) -> Int {
  let mut sum = 0
  for chunk in chunks {
    sum += convert_walkzzz(chunk)
  }
  sum
}

///|
fn convert_toolkit_chunks(chunks : Array[String]) -> Int {
  let mut sum = 0
  for chunk in chunks {
    sum += convert_toolkit(chunk)
  }
  sum
}

///|
fn readings_mine(chars : Array[Char]) -> Int {
  let mut sum = 0
  for c in chars {
    sum += @mine.char_pinyins(c).length()
  }
  sum
}

///|
fn readings_walkzzz(chars : Array[Char]) -> Int {
  let mut sum = 0
  for c in chars {
    sum += @walkzzz.PinyinHelper::convert_to_pinyin_array(c).length()
  }
  sum
}

///|
fn readings_toolkit(chars : Array[Char]) -> Int {
  let mut sum = 0
  for c in chars {
    match @toolkit.lookup_readings(c.to_int()) {
      Some(rs) => sum += rs.readings().length()
      None => ()
    }
  }
  sum
}

///|
fn bench_chunks_case(
  case : String,
  chunks : Array[String],
  iters : Int,
) -> Unit {
  let mut chars = 0
  for chunk in chunks {
    chars += chunk.length()
  }
  let (us_mine, ck_mine) = measure(iters, fn() { convert_mine_chunks(chunks) })
  report("CHUNKS", case, "justjavac/pinyin", chars, iters, us_mine, ck_mine)
  let (us_walk, ck_walk) = measure(iters, fn() {
    convert_walkzzz_chunks(chunks)
  })
  report("CHUNKS", case, "walkzzz/pinyin", chars, iters, us_walk, ck_walk)
  let (us_tool, ck_tool) = measure(iters, fn() {
    convert_toolkit_chunks(chunks)
  })
  report(
    "CHUNKS",
    case,
    "wjhfather/pinyin-toolkit",
    chars,
    iters,
    us_tool,
    ck_tool,
  )
}

///|
fn bench_scale() -> Unit {
  let lens : Array[Int] = [1000, 2000, 4000, 8000]
  for len in lens {
    let text = prose_text[:len].to_owned()
    let iters = 8000 / len
    let case = "len=\{len}"
    let (us_mine, ck_mine) = measure(iters, fn() { convert_mine(text) })
    report("SCALE", case, "justjavac/pinyin", len, iters, us_mine, ck_mine)
    let (us_walk, ck_walk) = measure(iters, fn() { convert_walkzzz(text) })
    report("SCALE", case, "walkzzz/pinyin", len, iters, us_walk, ck_walk)
    let (us_tool, ck_tool) = measure(iters, fn() { convert_toolkit(text) })
    report(
      "SCALE",
      case,
      "wjhfather/pinyin-toolkit",
      len,
      iters,
      us_tool,
      ck_tool,
    )
  }
}

///|
fn main {
  println(
    "corpus_sizes|prose=\{prose_text.length()}|phrase=\{phrase_corpus.length()}|single=\{single_char_corpus.length()}|mixed=\{mixed_corpus.length()}",
  )
  let sample = "重庆银行行长说：音乐很好听。"
  println("sample_mine|" + @mine.pinyin(sample))
  try {
    println(
      "sample_walkzzz|" +
      @walkzzz.PinyinHelper::convert_to_pinyin_string(sample, " "),
    )
  } catch {
    _ => println("sample_walkzzz|error")
  }
  match @toolkit.convert_text(sample, toolkit_lexicon, toolkit_options) {
    Ok(result) => println("sample_toolkit|" + result.rendered())
    Err(_) => println("sample_toolkit|error")
  }

  bench_chunks_case("prose", prose_bench, 3)
  bench_chunks_case("phrase", phrase_bench, 2)
  bench_chunks_case("single", single_bench, 3)
  bench_chunks_case("mixed", mixed_bench, 3)

  let chars = single_char_corpus.to_array()
  let n = chars.length()
  let (us_mine, ck_mine) = measure(5, fn() { readings_mine(chars) })
  report("CHAR", "all_readings", "justjavac/pinyin", n, 5, us_mine, ck_mine)
  let (us_walk, ck_walk) = measure(5, fn() { readings_walkzzz(chars) })
  report("CHAR", "all_readings", "walkzzz/pinyin", n, 5, us_walk, ck_walk)
  let (us_tool, ck_tool) = measure(5, fn() { readings_toolkit(chars) })
  report(
    "CHAR",
    "all_readings",
    "wjhfather/pinyin-toolkit",
    n,
    5,
    us_tool,
    ck_tool,
  )

  bench_scale()
}
