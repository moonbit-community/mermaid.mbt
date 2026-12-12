// Byte-for-byte comparison against upstream mermaid.
//
// Every `testdata/<type>/<name>.mmd` has a `<name>.svg` beside it, rendered
// by mermaid itself in the reference browser (see scripts/oracle.py and
// scripts/compare.py). The port must produce exactly that text.
//
// Where the port deliberately differs from upstream (it rejects input
// upstream draws as NaN, or draws what upstream gets wrong), a
// `<name>.port.svg` or `<name>.port.error` beside the fixture says what the
// port does instead; a `.port.error` holds the port's error message.

///|
/// Render every fixture under `testdata/<directory>` and return the names
/// of those whose output differs from the reference.
fn mismatches(directory : String) -> Array[String] raise {
  let root = "testdata/\{directory}"
  let failed = []
  let names = @fs.read_dir(root).to_owned()
  names.sort()
  let mut count = 0
  for name in names {
    guard name.strip_suffix(".mmd") is Some(stem) else { continue }
    let source = @fs.read_file_to_string("\{root}/\{name}")
    count += 1
    // A fixture may come with the site configuration it is rendered with.
    let site = "\{root}/\{stem}.site.json"
    let config = if @fs.path_exists(site) {
      @json.parse(@fs.read_file_to_string(site))
    } else {
      Json::object(Map([]))
    }
    // The port rejects this fixture on purpose, with this message.
    let port_error = "\{root}/\{stem}.port.error"
    if @fs.path_exists(port_error) {
      let want = @fs.read_file_to_string(port_error).trim_end().to_owned()
      try @mermaid.render(source, config~) catch {
        error =>
          if "\{error}" != want {
            failed.push("\{stem}: expected the error \{want}, got \{error}")
          }
      } noraise {
        _ => failed.push("\{stem}: expected an error")
      }
      continue
    }
    let port_svg = "\{root}/\{stem}.port.svg"
    // A fixture upstream rejects has an `.error` file instead of an SVG.
    if !@fs.path_exists("\{root}/\{stem}.svg") && !@fs.path_exists(port_svg) {
      try @mermaid.render(source, config~) catch {
        _ => ()
      } noraise {
        _ => failed.push("\{stem}: expected an error")
      }
      continue
    }
    let expected = @fs.read_file_to_string(
      if @fs.path_exists(port_svg) {
        port_svg
      } else {
        "\{root}/\{stem}.svg"
      },
    )
    let actual = @mermaid.render(source, config~) catch {
      error => {
        failed.push("\{stem}: \{Repr(error)}")
        continue
      }
    }
    if actual != expected {
      failed.push(stem.to_owned())
    }
  }
  if count == 0 {
    fail("no fixtures in \{root}")
  }
  failed
}

///|
test "pie" {
  json_inspect(mismatches("pie"), content=[])
}

///|
test "info" {
  json_inspect(mismatches("info"), content=[])
}

///|
test "packet" {
  json_inspect(mismatches("packet"), content=[])
}

///|
test "flowchart" {
  json_inspect(mismatches("flowchart"), content=[])
}
