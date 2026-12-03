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
    """<script>var s = '<scr'+'ipt>';</script>"""))
  doAssert tree.findAll("scr").len == 0
  doAssert tree.findAll("script")[0].innerText == """var s = '<scr'+'ipt>';"""

block styleRawText:
  let tree = parseHtml(newStringStream(
    "<style>a < b { color:red }</style><p>x</p>"))
  doAssert tree.findAll("style")[0].innerText == "a < b { color:red }"
  doAssert tree.findAll("p").len == 1

block titleRcdata:
  let tree = parseHtml(newStringStream(
    "<title>&amp; <b>x</b></title>"))
  doAssert tree.findAll("b").len == 0
  doAssert tree.findAll("title")[0].innerText == "& <b>x</b>"

block textareaRcdata:
  let tree = parseHtml(newStringStream(
    "<textarea><p>x</p>&amp;</textarea>"))
  doAssert tree.findAll("p").len == 0
  doAssert tree.findAll("textarea")[0].innerText == "<p>x</p>&"

block rawAmpersand:
  let tree = parseHtml(newStringStream("<script>&amp;</script>"))
  doAssert tree.findAll("script")[0].innerText == "&amp;"

block mixedCaseEndTag:
  let tree = parseHtml(newStringStream(
    "<script>a</SCRIPT><p>x</p>"))
  doAssert tree.findAll("script")[0].innerText == "a"
  doAssert tree.findAll("p").len == 1

block eofInScript:
  let tree = parseHtml(newStringStream("<script>abc"))
  doAssert tree.findAll("script")[0].innerText == "abc"
