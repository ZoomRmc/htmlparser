discard """
  matrix: "--mm:refc; --mm:orc"
  targets: "c js"
"""
## Red tests for attribute and character-reference handling.
## Expected values follow HTML character-reference rules, not the current
## parsexml attribute path.

import std/[streams, xmltree, assertions]
import ../../src/htmlparser

block bareAmpersand:
  ## Nim issue #23050: a bare `&` must not end attribute parsing.
  let tree = parseHtml(newStringStream("""<div><a href="&" class="CCC">TTT</a></div>"""))
  let a = tree.findAll("a")[0]
  doAssert a.attr("href") == "&"
  doAssert a.attr("class") == "CCC"
  doAssert tree.innerText == "TTT"

block namedAttributeEntity:
  ## Nim issue #19167: entities in attributes decode under HTML rules.
  let tree = parseHtml(newStringStream(
    """<div><meta name="metadata" content="&atilde;"></div>"""))
  let meta = tree.findAll("meta")[0]
  doAssert meta.attr("content") == "\u00E3"

block unknownAttributeEntity:
  let tree = parseHtml(newStringStream(
    """<div><a href="&bogus;" title="keep">x</a></div>"""))
  let a = tree.findAll("a")[0]
  doAssert a.attr("href") == "&bogus;"
  doAssert a.attr("title") == "keep"

block unquotedAndUrlAmpersands:
  let tree = parseHtml(newStringStream(
    """<div><a href=&x class=y>one</a><a href="?a=1&b=2">two</a></div>"""))
  let a = tree.findAll("a")
  doAssert a.len == 2
  doAssert a[0].attr("href") == "&x"
  doAssert a[0].attr("class") == "y"
  doAssert a[1].attr("href") == "?a=1&b=2"
