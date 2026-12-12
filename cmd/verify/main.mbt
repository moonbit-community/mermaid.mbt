///|
/// Verify and benchmark every `testdata/**/<name>.mmd` fixture byte-for-byte
/// against its reference `.svg` (or required `.error` file), with the port
/// as it is in this checkout.
///
/// Where the port deliberately differs from upstream, a `<name>.port.svg`
/// or `<name>.port.error` beside the fixture is checked instead; a
/// `.port.error` holds the port's error message exactly.
///
/// Usage:
///   moon run --target native --release cmd/verify
///   moon run --target native --release cmd/verify -- --repeat 3 gantt sequence
///   moon run --target native cmd/verify -- -v testdata/gantt

///|
fn collect_dirs(root : String, out : Array[String]) -> Unit raise @fs.IOError {
  let entries = @fs.read_dir(root).to_owned()
  entries.sort()
  let mut has_mmd = false
  let subdirs : Array[String] = []
  for name in entries {
    let path = "\{root}/\{name}"
    if name.has_suffix(".mmd") {
      has_mmd = true
    } else if @fs.is_dir(path) {
      subdirs.push(path)
    }
  }
  if has_mmd {
    out.push(root)
  }
  for sub in subdirs {
    collect_dirs(sub, out)
  }
}

///|
fn first_diff_offset(a : String, b : String) -> Int32 {
  let limit = a.length().min(b.length())
  for i in 0..<limit {
    if a[i] != b[i] {
      return i
    }
  }
  limit
}

///|
fn snippet_around(s : String, pos : Int32) -> String {
  let start = if pos > 40 { pos - 40 } else { 0 }
  let end = (pos + 40).min(s.length())
  // Avoid slicing mid-surrogate pair.
  let start = if start < s.length() && s[start] >= 0xDC00 && s[start] <= 0xDFFF {
    start + 1
  } else {
    start
  }
  let end = if end < s.length() && s[end] >= 0xDC00 && s[end] <= 0xDFFF {
    end - 1
  } else {
    end
  }
  if start >= end {
    ""
  } else {
    s[start:end].to_owned()
  }
}

///|
fn format_ms(us : Double) -> String {
  let tenths = (us / 100.0 + 0.5).floor().to_int64()
  let whole = tenths / 10L
  let frac = tenths % 10L
  "\{whole}.\{frac}"
}

///|
enum Expected {
  Svg(String)
  /// Any error, or, from a `.port.error` file, exactly this message.
  ExpectError(String?)
  MissingReference
}

///|
fn verify_dir(
  dir : String,
  repeat : Int32,
  verbose : Bool,
) -> (Int32, Int32, Double) raise {
  let entries = @fs.read_dir(dir).to_owned()
  entries.sort()
  let fixtures : Array[(String, String, Json, Expected)] = []
  for name in entries {
    guard name.strip_suffix(".mmd") is Some(stem) else { continue }
    let source = @fs.read_file_to_string("\{dir}/\{name}")
    let site = "\{dir}/\{stem}.site.json"
    let config = if @fs.path_exists(site) {
      @json.parse(@fs.read_file_to_string(site))
    } else {
      Json::object(Map([]))
    }
    let port_svg_path = "\{dir}/\{stem}.port.svg"
    let port_err_path = "\{dir}/\{stem}.port.error"
    let svg_path = "\{dir}/\{stem}.svg"
    let err_path = "\{dir}/\{stem}.error"
    let expected = if @fs.path_exists(port_svg_path) {
      Svg(@fs.read_file_to_string(port_svg_path))
    } else if @fs.path_exists(port_err_path) {
      ExpectError(
        Some(@fs.read_file_to_string(port_err_path).trim_end().to_owned()),
      )
    } else if @fs.path_exists(svg_path) {
      Svg(@fs.read_file_to_string(svg_path))
    } else if @fs.path_exists(err_path) {
      ExpectError(None)
    } else {
      MissingReference
    }
    fixtures.push((stem.to_owned(), source, config, expected))
  }
  let mut failed = 0
  let mut best_us = @double.infinity
  for run_idx in 0..<repeat {
    let t0 = @bench.monotonic_clock_start()
    for fixture in fixtures {
      let (stem, source, config, expected) = fixture
      match expected {
        MissingReference =>
          if run_idx == 0 {
            failed += 1
            println(
              "FAIL \{dir}/\{stem}: missing both \{stem}.svg and \{stem}.error",
            )
          }
        ExpectError(want) => {
          let outcome = try {
            @mermaid.render(source, config~) |> ignore
            None
          } catch {
            error => Some("\{error}")
          }
          if run_idx == 0 {
            match (outcome, want) {
              (None, _) => {
                failed += 1
                println("FAIL \{dir}/\{stem}: expected an error, but rendered")
              }
              (Some(actual), Some(want)) if actual != want => {
                failed += 1
                println(
                  "FAIL \{dir}/\{stem}: expected the error \{want}, got \{actual}",
                )
              }
              _ => ()
            }
          }
        }
        Svg(want) => {
          let actual = @mermaid.render(source, config~) catch {
            err => {
              if run_idx == 0 {
                failed += 1
                println("FAIL \{dir}/\{stem}: \{err}")
              }
              continue
            }
          }
          if actual != want && run_idx == 0 {
            failed += 1
            let pos = first_diff_offset(actual, want)
            println(
              "FAIL \{dir}/\{stem}: differs at UTF-16 offset \{pos} (actual=\{actual.length()}, expected=\{want.length()})",
            )
            if verbose {
              println("  actual  : \{snippet_around(actual, pos)}")
              println("  expected: \{snippet_around(want, pos)}")
            }
          }
        }
      }
    }
    let elapsed_us = @bench.monotonic_clock_end(t0)
    if elapsed_us < best_us {
      best_us = elapsed_us
    }
  }
  (fixtures.length(), failed, best_us)
}

///|
fn main {
  let args = @env.args()
  let mut repeat = 1
  let mut verbose = false
  let targets : Array[String] = []
  let mut i = 1
  while i < args.length() {
    match args[i] {
      "-v" | "--verbose" => verbose = true
      "--repeat" => {
        i += 1
        if i >= args.length() {
          println("Error: --repeat requires a positive integer argument")
          @env.exit(1)
        }
        let parsed = @string.parse_int(args[i]) catch {
          _ => {
            println("Error: invalid --repeat value: \{args[i]}")
            @env.exit(1)
            0
          }
        }
        if parsed < 1 {
          println("Error: --repeat must be >= 1, got \{parsed}")
          @env.exit(1)
        }
        repeat = parsed
      }
      arg =>
        if arg.has_prefix("testdata/") || arg == "testdata" {
          targets.push(arg)
        } else {
          targets.push("testdata/\{arg}")
        }
    }
    i += 1
  }
  let dirs : Array[String] = []
  try {
    if targets.is_empty() {
      collect_dirs("testdata", dirs)
    } else {
      for t in targets {
        collect_dirs(t, dirs)
      }
    }
  } catch {
    @fs.IOError(msg) => {
      println("Error discovering fixtures: \{msg}")
      @env.exit(1)
    }
  }
  let mut total_fixtures = 0
  let mut total_failed = 0
  let mut total_us = 0.0
  for dir in dirs {
    let result : (Int32, Int32, Double)? = Some(
      verify_dir(dir, repeat, verbose),
    ) catch {
      err => {
        println("Error verifying \{dir}: \{@debug.to_string(err)}")
        None
      }
    }
    guard result is Some((count, failed, elapsed_us)) else { @env.exit(1) }
    total_fixtures += count
    total_failed += failed
    total_us += elapsed_us
    let status = if failed == 0 { "OK" } else { "FAIL(\{failed})" }
    println("\{status}\t\{count}\t\{format_ms(elapsed_us)} ms\t\{dir}")
  }
  println(
    "TOTAL: \{total_fixtures - total_failed}/\{total_fixtures} passed (\{total_failed} failed) in \{format_ms(total_us)} ms (sum of per-dir bests of \{repeat})",
  )
  if total_fixtures == 0 || total_failed > 0 {
    @env.exit(1)
  }
}
