discard """
  matrix: "--mm:refc; --mm:orc"
  targets: "c js"
"""
## Red tests for RCDATA, RAWTEXT and script-data tokenization.
## Inner `<` and `&` must be text inside these elements.

import std/[streams, xmltree, assertions]
import ../../src/htmlparser

block scriptLessThan:
  ## Nim issue #12202.
  let tree = parseHtml(newStringStream(
    "<script>if(window<window){}</script><p>ok</p>"))
  doAssert tree.findAll("window").len == 0
  let script = tree.findAll("script")
  doAssert script.len == 1
  doAssert script[0].innerText == "if(window<window){}"
  doAssert tree.findAll("p").len == 1

block scriptString:
  ## Nim issue #20870.
  let tree = parseHtml(newStringStream(
    """<div><script>var s = '<scr'+'ipt>';</script></div>"""))
  doAssert tree.findAll("scr").len == 0
  doAssert tree.findAll("script")[0].innerText == """var s = '<scr'+'ipt>';"""

block styleRawText:
  let tree = parseHtml(newStringStream(
    "<div><style>a < b { color:red }</style><p>x</p></div>"))
  doAssert tree.findAll("style")[0].innerText == "a < b { color:red }"
  doAssert tree.findAll("p").len == 1

block titleRcdata:
  let tree = parseHtml(newStringStream(
    "<div><title>&amp; <b>x</b></title></div>"))
  doAssert tree.findAll("b").len == 0
  doAssert tree.findAll("title")[0].innerText == "& <b>x</b>"

block textareaRcdata:
  let tree = parseHtml(newStringStream(
    "<div><textarea><p>x</p>&amp;</textarea></div>"))
  doAssert tree.findAll("p").len == 0
  doAssert tree.findAll("textarea")[0].innerText == "<p>x</p>&"

block rawAmpersand:
  let tree = parseHtml(newStringStream("<div><script>&amp;</script></div>"))
  doAssert tree.findAll("script")[0].innerText == "&amp;"

block mixedCaseEndTag:
  let tree = parseHtml(newStringStream(
    "<div><script>a</SCRIPT><p>x</p></div>"))
  doAssert tree.findAll("script")[0].innerText == "a"
  doAssert tree.findAll("p").len == 1

block eofInScript:
  let tree = parseHtml(newStringStream("<div><script>abc"))
  doAssert tree.findAll("script")[0].innerText == "abc"

block plaintext:
  let tree = parseHtml(newStringStream(
    "<div><plaintext><b>x</b>&amp;"))
  doAssert tree.findAll("b").len == 0
  doAssert tree.findAll("plaintext")[0].innerText == "<b>x</b>&amp;"

block rcdataUnknownReference:
  let tree = parseHtml(newStringStream(
    "<div><title>&bogus; ok</title></div>"))
  doAssert tree.findAll("title")[0].innerText == "&bogus; ok"

block scriptSlashText:
  let tree = parseHtml(newStringStream(
    "<div><script>a/script>b</script></div>"))
  doAssert tree.findAll("script")[0].innerText == "a/script>b"
