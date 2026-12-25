///|
/// What mermaid 12.2.0's `sanitizeText` (DOMPurify 3.4.12, `securityLevel:
/// strict`) makes of hostile label text. The expected values come from
/// DOMPurify itself, run on the same inputs in Chrome 159.
let hostile_labels : Array[(String, String)] = [
  (
    "<svg></p><style><a id=\"</style><img src=1 onerror=alert(1)>\">", "<svg></svg><p></p><img src=\"1\">\"&gt;",
  ),
  (
    "<svg><p><style><a id=\"</style><img src=1 onerror=alert(1)>\"></p></svg>", "<svg></svg><p><img src=\"1\">\"&gt;</p>",
  ),
  (
    "<math><mtext><table><mglyph><style><!--</style><img title=\"--&gt;&lt;/mglyph&gt;&lt;img&Tab;src=1&Tab;onerror=alert(1)&gt;\">",
    "<math><mtext><table></table></mtext></math>",
  ),
  (
    "<math><mtext><h1><a><h6></a></h6><mglyph><svg><mtext><style><a title=\"</style><img src onerror=alert(1)>\"></style></h1>",
    "<math><mtext><h1><a></a></h1><h6><a></a></h6></mtext></math>",
  ),
  ("<noscript><p title=\"</noscript><img src=x onerror=alert(1)>\">", "<p></p>"),
  (
    "<svg><a><foreignobject><a><table><a></table><style><!--</style></svg><a id=\"-><img src onerror=alert(1)>\">.",
    "<svg><a></a></svg><a id=\"-&gt;&lt;img src onerror=alert(1)&gt;\">.</a>",
  ),
  (
    "<math><mi><mglyph><svg><mtext><textarea><path id=\"</textarea><img onerror=alert(1) src>\"></textarea></mtext></svg></mglyph></mi></math>",
    "<math><mi><mglyph></mglyph></mi></math>",
  ),
  (
    "<math><mi><mglyph><svg><mtext><textarea><a title=\"</textarea><img src onerror=alert(1)>\"></textarea>",
    "<math><mi><mglyph></mglyph></mi></math>",
  ),
  (
    "<svg><style><img src=x onerror=alert(1)></style></svg>", "<svg></svg><img src=\"x\">",
  ),
  ("<a href=\"&#14;javascript:alert(1)\">x</a>", "<a>x</a>"),
  ("<a href=\"java\tscript:alert(1)\">x</a>", "<a>x</a>"),
  ("<a href=\"java&NewLine;script:alert(1)\">x</a>", "<a>x</a>"),
  ("<img src=x onerror=alert(1)//", ""),
  ("<img src=\"x\" onerror=\"alert(1)\"", ""),
  ("<svg/onload=alert(1)>", "<svg></svg>"),
  ("<iframe srcdoc=\"<script>alert(1)</script>\">", ""),
  ("<object data=\"javascript:alert(1)\">", ""),
  ("<embed src=\"javascript:alert(1)\">", ""),
  (
    "<svg><animate attributeName=href to=javascript:alert(1)><a><text>x</text></a></svg>",
    "<svg><a><text>x</text></a></svg>",
  ),
  (
    "<svg><set attributeName=\"href\" to=\"javascript:alert(1)\"/></svg>", "<svg></svg>",
  ),
  (
    "<svg><use href=\"data:image/svg+xml,<svg id=x><script>alert(1)</script></svg>#x\"/></svg>",
    "<svg></svg>",
  ),
  ("<a href=\"javascript&colon;alert(1)\">x</a>", "<a>x</a>"),
  ("<a href=\"&#106;avascript:alert(1)\">x</a>", "<a>x</a>"),
  ("<details open ontoggle=alert(1)>", "<details open=\"\"></details>"),
  ("<input autofocus onfocus=alert(1)>", "<input>"),
  ("<marquee onstart=alert(1)>x</marquee>", "<marquee>x</marquee>"),
  ("<video><source onerror=alert(1)></video>", "<video><source></video>"),
  ("<body onload=alert(1)>", ""),
  ("<meta http-equiv=refresh content=\"0;url=javascript:alert(1)\">", ""),
  ("<base href=javascript:/>", ""),
  ("<link rel=import href=x>", ""),
  ("<style>@import 'x'</style><b>y</b>", "<b>y</b>"),
  (
    "<div style=\"background:url(javascript:alert(1))\">x</div>", "<div style=\"background:url(javascript:alert(1))\">x</div>",
  ),
  (
    "<a href=\"x\" target=\"_blank\" rel=\"opener\">x</a>", "<a href=\"x\" rel=\"noopener\" target=\"_blank\">x</a>",
  ),
  ("<A HREF=x TARGET=_BLANK>x</A>", "<a href=\"x\" target=\"_BLANK\">x</a>"),
  ("<a target=' _blank '>x</a>", "<a rel=\"noopener\" target=\"_blank\">x</a>"),
  (
    "<svg><a xlink:href=\"javascript:alert(1)\"><text>x</text></a></svg>", "<svg><a><text>x</text></a></svg>",
  ),
  ("<math href=\"javascript:alert(1)\">x</math>", "<math>x</math>"),
  (
    "<math><maction actiontype=statusline xlink:href=javascript:alert(1)>x</maction></math>",
    "<math>x</math>",
  ),
  (
    "<textarea><img src=x onerror=alert(1)></textarea>", "<textarea>&lt;img src=x onerror=alert(1)&gt;</textarea>",
  ),
  ("<title><img src=x onerror=alert(1)></title>", ""),
  ("<xmp><img src=x onerror=alert(1)></xmp>", ""),
  ("<noembed><img src=x onerror=alert(1)></noembed>", ""),
  ("<noframes><img src=x onerror=alert(1)></noframes>", ""),
  ("<plaintext><img src=x onerror=alert(1)>", ""),
  ("<!--<img src=x onerror=alert(1)>-->", ""),
  ("<![CDATA[<img src=x onerror=alert(1)>]]>", "]]&gt;"),
  (
    "<svg><![CDATA[><img src=x onerror=alert(1)>]]></svg>", "<svg>&gt;&lt;img src=x onerror=alert(1)&gt;</svg>",
  ),
  (
    "<div id=\"x\"><b>y</b></div><table><tr><td><svg><title><style><img src=x onerror=1></style></title></svg>",
    "<div id=\"x\"><b>y</b></div><table><tbody><tr><td><svg><title></title></svg></td></tr></tbody></table>",
  ),
  (
    "<b>A</b><table><tr><td>1</td></tr><b>B</b></table>", "<b>A</b><b>B</b><table><tbody><tr><td>1</td></tr></tbody></table>",
  ),
  (
    "<table><td>a<table><td>b</table>c</table>", "<table><tbody><tr><td>a<table><tbody><tr><td>b</td></tr></tbody></table>c</td></tr></tbody></table>",
  ),
  (
    "<p>a<table><tr><td>b</table>", "<p>a<table><tbody><tr><td>b</td></tr></tbody></table></p>",
  ),
  (
    "<table><caption>c<td>x</table>", "<table><caption>c</caption><tbody><tr><td>x</td></tr></tbody></table>",
  ),
  (
    "<table><colgroup><col span=2><tr><td>x</table>", "<table><colgroup><col span=\"2\"></colgroup><tbody><tr><td>x</td></tr></tbody></table>",
  ),
  (
    "<table><input type=hidden name=x><tr><td>y</table>", "<table><input type=\"hidden\" name=\"x\"><tbody><tr><td>y</td></tr></tbody></table>",
  ),
  ("<a><table><a>x</table></a>", "<a></a><a>x</a><table></table>"),
  (
    "<b><table><td><i>x</table>y", "<b><table><tbody><tr><td><i>x</i></td></tr></tbody></table>y</b>",
  ),
  ("<table>x<script>alert(1)</script>y</table>", "xy<table></table>"),
  ("<li>a<li>b", "<li>a</li><li>b</li>"),
  ("<dd>x<dt>y", "<dd>x</dd><dt>y</dt>"),
  ("<h1>a<h2>b", "<h1>a</h1><h2>b</h2>"),
  ("<p><h1>x</p>", "<p></p><h1>x<p></p></h1>"),
  ("<button><button>x", "<button></button><button>x</button>"),
  ("<a href=1><div>b</a>c", "<a href=\"1\"></a><div><a href=\"1\">b</a>c</div>"),
  ("<b><p>x</b>y</p>", "<b></b><p><b>x</b>y</p>"),
  ("<i><b><u><s>x</i>y", "<i><b><u><s>x</s></u></b></i><b><u><s>y</s></u></b>"),
  ("<ruby>a<rt>b<rp>c</ruby>", "<ruby>a<rt>b</rt><rp>c</rp></ruby>"),
  ("<ruby><rb>a<rtc>b</ruby>", "<ruby>ab</ruby>"),
  ("<option>a<option>b", "<option>a</option><option>b</option>"),
  ("<b onclick=alert(1)>bold</b> text", "<b>bold</b> text"),
  ("<script>alert(1)</script>after script", "after script"),
  ("<iframe src=javascript:alert(1)></iframe>after iframe", "after iframe"),
  ("<i onmouseover=alert(1)>edge</i>", "<i>edge</i>"),
  ("<a href='javascript:alert(1)'>js link</a>", "<a>js link</a>"),
  (
    "<a href=https://example.com target=_blank>safe link</a>", "<a href=\"https://example.com\" rel=\"noopener\" target=\"_blank\">safe link</a>",
  ),
  ("<style>*{color:red}</style>no style", "no style"),
  (
    "<noscript><p title='</noscript><img src=x onerror=alert(1)>'>noscript</p></noscript>tail",
    "<p>noscript</p>tail",
  ),
  (
    "<svg></p><style><a id='</style><img src=1 onerror=alert(1)>'>", "<svg></svg><p></p><img src=\"1\">'&gt;",
  ),
  (
    "<math><mtext><table><mglyph><style><!--</style><img title='--&gt;&lt;/mglyph&gt;&lt;img src=1 onerror=alert(1)&gt;'>",
    "<math><mtext><table></table></mtext></math>",
  ),
  ("<b/onclick=alert(1)>slash</b>", "<b>slash</b>"),
  ("<a href='jav&#x61;script:alert(1)'>encoded</a>", "<a>encoded</a>"),
  (
    "<span style='color:red' onmouseover='alert(1)'>red</span>", "<span style=\"color:red\">red</span>",
  ),
  ("<svg><g onload=alert(1)></g></svg>x", "<svg><g></g></svg>x"),
  (
    "<details open ontoggle=alert(1)>t</details>", "<details open=\"\">t</details>",
  ),
  ("<img src=x onerror=alert(1)>", "<img src=\"x\">"),
  (
    "<p>x</p><svg><p><style><img src=x onerror=alert(1)></style></p></svg>", "<p>x</p><svg></svg><p></p>",
  ),
  ("<object data=javascript:alert(1)>obj</object>", "obj"),
  ("<embed src=javascript:alert(1)>emb", "emb"),
  ("<xmp><img src=x onerror=alert(1)></xmp>after xmp", "after xmp"),
  ("<title><img src=x onerror=alert(1)></title>t", "t"),
  ("<!--<img src=x onerror=alert(1)>-->comment", "comment"),
  ("<p>a<b>b</p>c", "<p>a<b>b</b></p><b>c</b>"),
  ("<style>x</style>abc", "abc"),
  (
    "<a href=\"javascript:alert(1)\" target=_blank>x</a>", "<a rel=\"noopener\" target=\"_blank\">x</a>",
  ),
  ("<svg><p>x</svg>", "<svg></svg><p>x</p>"),
  ("<math><mi><b>x", "<math><mi><b>x</b></mi></math>"),
  ("a < b & c", "a &lt; b &amp; c"),
  (
    "<table><tr><td>x</table>", "<table><tbody><tr><td>x</td></tr></tbody></table>",
  ),
  (" <b>x", " <b>x</b>"),
  ("<frameset>", ""),
  ("<a title='<x>'>t</a>", "<a title=\"&lt;x&gt;\">t</a>"),
  ("<script>alert(1)</script>ok", "ok"),
  ("<iframe src=x></iframe>y", "y"),
  ("<img/onerror=alert(1) src=x>", "<img src=\"x\">"),
  ("<a href=\"jav&#x61;script:alert(1)\">x</a>", "<a>x</a>"),
  (
    "<svg><g onload=alert(1)><a xlink:href=\"javascript:x\">y</a></g></svg>", "<svg><g><a>y</a></g></svg>",
  ),
  ("<b is=foo>x</b>", "<b is=\"\">x</b>"),
  ("<div id=cookie name=body>x</div>", "<div>x</div>"),
  (
    "<span data-x=1 aria-label=y foo=z>q</span>", "<span data-x=\"1\" aria-label=\"y\">q</span>",
  ),
  ("Hello<br/>World", "Hello<br>World"),
  ("<b>a<i>b</b>c</i>d", "<b>a<i>b</i></b><i>c</i>d"),
  ("<p>1<p>2", "<p>1</p><p>2</p>"),
  ("<ul><li>a<li>b</ul>", "<ul><li>a</li><li>b</li></ul>"),
  (
    "<math><mtext><table><mglyph><style><img src=x onerror=alert(1)>", "<math><mtext><table></table></mtext></math>",
  ),
  ("<!--x--><b>y</b>", "<b>y</b>"),
  ("&lt;b&gt;", "&lt;b&gt;"),
  ("x&amp;y<b>z</b>", "x&amp;y<b>z</b>"),
  (
    "<a href=\"https://example.com\" target=\"_self\">l</a>", "<a href=\"https://example.com\" target=\"_self\">l</a>",
  ),
  ("<textarea><b>x</b></textarea>", "<textarea>&lt;b&gt;x&lt;/b&gt;</textarea>"),
  ("<title>t</title>body", "body"),
  ("<xmp><b></xmp>", ""),
  ("<plaintext><b>", ""),
  (
    "<img src=\"data:image/png;base64,AAA\">", "<img src=\"data:image/png;base64,AAA\">",
  ),
  ("<a href=\"data:text/html,x\">d</a>", "<a>d</a>"),
  ("<svg><foreignObject><p>x</p></foreignObject></svg>", "<svg></svg>"),
  ("<svg><desc><b>x</b></desc></svg>", "<svg><desc></desc></svg>"),
  (
    "<math><annotation-xml encoding=\"text/html\"><b>x</b></annotation-xml></math>",
    "<math></math>",
  ),
  ("<a href=x><a href=y>z</a></a>", "<a href=\"x\"></a><a href=\"y\">z</a>"),
  (
    "<table><b>x</b><tr><td>y</td></tr></table>", "<b>x</b><table><tbody><tr><td>y</td></tr></tbody></table>",
  ),
  ("<p><table>x</table>", "<p>x<table></table></p>"),
  (
    "<svg viewBox=\"0 0 1 1\" preserveAspectRatio=x><clipPath/></svg>", "<svg viewBox=\"0 0 1 1\" preserveAspectRatio=\"x\"><clipPath></clipPath></svg>",
  ),
  ("<font color=red>r</font>", "<font color=\"red\">r</font>"),
  (
    "<svg><font color=red>x</font></svg>", "<svg></svg><font color=\"red\">x</font>",
  ),
  ("<b>unclosed", "<b>unclosed</b>"),
  ("<scr<script>ipt>alert(1)</script>", "ipt&gt;alert(1)"),
  ("<a href=\" javascript:x\">a</a>", "<a>a</a>"),
  ("<a href=\"\u{1}javascript:x\">a</a>", "<a>a</a>"),
  (
    "<span style=\"color:red\" class=c>x</span>", "<span style=\"color:red\" class=\"c\">x</span>",
  ),
  ("<input type=hidden value=\" v \">", "<input type=\"hidden\" value=\" v \">"),
  (
    "<label for=x>l</label><div for=y>d</div>", "<label for=\"x\">l</label><div>d</div>",
  ),
  (
    "<a target=_blank rel=nofollow href=x>r</a>", "<a rel=\"noopener\" href=\"x\" target=\"_blank\">r</a>",
  ),
  ("<svg><a target=_blank>x</a></svg>", "<svg><a>x</a></svg>"),
  ("<div>\n x \n</div>", "<div>\n x \n</div>"),
  ("<pre>\n\nx</pre>", "<pre>x</pre>"),
  ("<head><b>x</b>", "<b>x</b>"),
  ("<body onload=alert(1)>y", "y"),
  ("<html><b>z</b></html>", "<b>z</b>"),
  ("</p>", ""),
  ("</br>", "<br>"),
  ("<image src=x>", "<img src=\"x\">"),
  ("<isindex>", ""),
  ("<keygen>", ""),
  ("<nobr><nobr>x", "<nobr></nobr><nobr>x</nobr>"),
  ("<b><b><b><b>x</b></b></b></b>", "<b><b><b><b>x</b></b></b></b>"),
  ("<object data=x><param name=y></object>", ""),
  ("<div><a>1<div>2</a>3</div>", "<div><a>1</a><div><a>2</a>3</div></div>"),
  ("<svg><script>alert(1)</script></svg>", "<svg></svg>"),
  (
    "<svg><![CDATA[<img src=x onerror=1>]]></svg>", "<svg>&lt;img src=x onerror=1&gt;</svg>",
  ),
  ("<![CDATA[x]]>", ""),
  ("<?php x ?>y", "y"),
  ("<!DOCTYPE html><b>x", "<b>x</b>"),
  ("<a href=x>&copy=1</a>", "<a href=\"x\">\u{a9}=1</a>"),
  ("<a title=\"&copy=1\">x</a>", "<a title=\"&amp;copy=1\">x</a>"),
  ("<b>&#0;</b>", "<b>\u{fffd}</b>"),
  ("<b>\u{0}</b>", "<b></b>"),
]

///|
test "sanitize_label_text matches DOMPurify on hostile labels" {
  for case in hostile_labels {
    let (input, expected) = case
    let got = @dom.sanitize_label_text(
      input,
      security_level=Some("strict"),
      html_labels=true,
    )
    if got != expected {
      fail(
        "sanitizing \{input.escape()}: got \{got.escape()}, expected \{expected.escape()}",
      )
    }
  }
}

///|
test "purify keeps <style> unless it is forbidden" {
  let text = "<b onclick=x>a</b><style>s</style>b"
  inspect(@dom.purify(text), content="<b>a</b><style>s</style>b")
  inspect(@dom.purify(text, forbid_style=true), content="<b>a</b>b")
}

///|
test "sanitize_label_text under the other security levels" {
  let text = "<img src=x onerror=alert(1)><br>a=b"
  // `loose` skips the first pass; the second still drops handlers.
  inspect(
    @dom.sanitize_label_text(
      text,
      security_level=Some("loose"),
      html_labels=true,
    ),
    content="<img src=\"x\"><br>a=b",
  )
  // Any other level escapes the markup but for line breaks; the
  // sanitizer then decodes `&equals;` back to `=`.
  inspect(
    @dom.sanitize_label_text(text, security_level=None, html_labels=true),
    content="&lt;img src=x onerror=alert(1)&gt;<br>a=b",
  )
  // Without HTML labels only the second pass runs.
  inspect(
    @dom.sanitize_label_text(
      text,
      security_level=Some("strict"),
      html_labels=false,
    ),
    content="<img src=\"x\"><br>a=b",
  )
}

///|
test "text without markup is returned as it is" {
  inspect(
    @dom.sanitize_label_text(
      "a & b &amp; c > d",
      security_level=Some("strict"),
      html_labels=true,
    ),
    content="a & b &amp; c > d",
  )
}

///|
test "markup whose parse is not modelled is refused" {
  for
    text in [
      "<template><img src=x onerror=alert(1)></template>", "<select><option>x</select>",
      "<form><input name=attributes></form>", "<!DOCTYPE html PUBLIC \"x\"><b>y</b>",
    ] {
    let refused = try
      @dom.sanitize_label_text(
        text,
        security_level=Some("strict"),
        html_labels=true,
      )
    catch {
      @dom.Unmodelled(_) => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg="\{text} should be refused")
  }
}

///|
test "a frameset leaves nothing" {
  inspect(@dom.purify("<frameset><frame src=x>"), content="")
}

///|
test "the fast path decides character references" {
  // Chrome's fast-path parser takes this markup and reads `&#x;` as
  // U+FFFD, where the standard's parser keeps it as text.
  inspect(
    @dom.purify("<b title=\"&#x;\">y</b>"),
    content="<b title=\"\u{fffd}\">y</b>",
  )
}

///|
/// Where Chrome's parser leaves the standard, or goes beyond jsdom's.
/// Expected results are DOMPurify 3.4.12 run in Chrome 159.
test "purify follows Chrome's parser" {
  let cases = [
    // `search` is no special element: the adoption agency and end tags
    // pass over it.
    ("<em><search>a</em>b", "<em><search>a</search></em>b"),
    (
      "<optgroup><search></optgroup>x", "<optgroup><search></search></optgroup>x",
    ),
    // A formatting element with an `is` attribute stays off the list of
    // active formatting elements.
    ("<small is><pre>x</small>y", "<small is=\"\"><pre>xy</pre></small>"),
    ("<b is>1<i>2</b>3", "<b is=\"\">1<i>2</i></b><i>3</i>"),
    // Processing instructions are nodes, written `<?target data?>`, that
    // DOMPurify removes; `xml` targets and EOF follow the standard.
    ("<u>&lt;x<?y z?>w</u>", "<u>&lt;xw</u>"),
    ("<u>&lt;x<?y <b?>w</u>", ""),
    ("<p><?xml v?>a", "<p>a</p>"),
    ("<p><?y", "<p></p>"),
    // CDATA sections are read under any element that is not HTML.
    (
      "<svg><title><![CDATA[<b>x</b>]]></title></svg>", "<svg><title>&lt;b&gt;x&lt;/b&gt;</title></svg>",
    ),
    // Under SVG an end tag takes SVG's case before the HTML rules see it.
    ("<clipPath><svg></clipPath>&", ""),
    // NUL is dropped from text outside foreign content, and ends a
    // character reference; elsewhere it reads U+FFFD.
    ("\u{0}\t<b>x</b>", "<b>x</b>"),
    ("<b>\u{0}</b><\u{0}", "<b></b>&lt;\u{fffd}"),
    ("<p>&lt\u{0};</p>", "<p>&lt;;</p>"),
    ("<svg><text>a\u{0}b</text></svg>", "<svg><text>a\u{fffd}b</text></svg>"),
    ("\u{0}<link><b>x</b>", "<b>x</b>"),
  ]
  for case in cases {
    let (input, expected) = case
    assert_eq(@dom.purify(input), expected, msg="purify(\{input.escape()})")
  }
}

///|
test "the markup probe starts afresh every time" {
  // DOMPurify resets its global probe's `lastIndex` before each test, so
  // the same input is removed every time.
  for _ in 0..<3 {
    inspect(@dom.purify("<u>&lt;a<!---->b</u>"), content="")
  }
}
