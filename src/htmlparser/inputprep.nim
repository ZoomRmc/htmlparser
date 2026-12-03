## Prepares HTML text for `std/parsexml`.
##
## The XML tokenizer only decodes five named entities and treats a bare `&`
## as a hard error that drops the rest of the attribute list. This module
## rewrites character references before tokenization:
##
## * a bare `&` becomes `&amp;`;
## * a known named reference in an attribute becomes numeric references, so
##   `parsexml` decodes it without needing its five-name table;
## * an unknown `&name;` becomes `&amp;name;` and stays literal;
## * numeric references and known text references are left alone.
##
## It also shields text that the XML tokenizer would treat as markup:
## `title`/`textarea` are RCDATA, `style`/`xmp`/`iframe`/`noembed`/`noframes`
## and `script` are RAWTEXT, and `plaintext` consumes the rest of the input.
## The scan tracks tags, comments, declarations and attribute values. It does
## not build a tree and does not implement script escaped states.

import std/[strutils, unicode]
import ./entitylookup

type PrepState = enum
  enumText, enumTag, enumAfterEquals, enumAttrQuoted, enumAttrUnquoted,
  enumComment, enumDeclaration, enumRawText, enumRcdata, enumPlaintext

const
  AsciiAlphaNumeric = {'A'..'Z', 'a'..'z', '0'..'9'}
  AsciiWhitespace = {' ', '\t', '\L', '\c', '\f'}

func rawKind(tag: string): PrepState =
  case tag
  of "title", "textarea": enumRcdata
  of "style", "xmp", "iframe", "noembed", "noframes", "script": enumRawText
  of "plaintext": enumPlaintext
  else: enumText

func endsRawTag(s: string; i: int; tag: string): bool =
  ## True when `s[i..]` starts with an appropriate end tag for `tag`.
  if s[i] != '<': return false
  if i + 1 >= s.len or s[i + 1] != '/': return false
  var j = i + 2
  if j + tag.len >= s.len: return false
  if cmpIgnoreCase(s[j ..< j + tag.len], tag) != 0: return false
  j += tag.len
  s[j] in AsciiWhitespace or s[j] in {'/', '>'}

func numericRefs(text: string): string =
  ## Encodes UTF-8 text as decimal character references.
  for rune in text.runes:
    result.add "&#" & $rune.ord & ";"

proc normalizeRef(s: string; i: int; inAttr: bool): tuple[text: string; consumed: int] =
  ## Normalizes the reference starting at `s[i]`, which must be `&`.
  if i + 1 >= s.len: return ("&amp;", 1)
  if s[i + 1] == '#': return ("&", 1) # parsexml handles numeric forms

  var j = i + 1
  while j < s.len and s[j] in AsciiAlphaNumeric: inc j
  if j == i + 1:
    return ("&amp;", 1)                 # bare `&`
  if j >= s.len or s[j] != ';':
    return ("&", 1)                     # legacy no-semicolon form: preserve

  let name = s[i + 1 ..< j]
  let decoded = entityToUtf8(name)
  if decoded.len == 0:
    return ("&amp;" & name & ";", j - i + 1)
  if inAttr:
    return (numericRefs(decoded), j - i + 1)
  (s[i .. j], j - i + 1)

proc prepareInput*(html: string): string =
  ## Rewrites references and raw text so `std/parsexml` sees XML-safe input.
  var
    i = 0
    state = enumText
    quote = '\0'
    tagBuf = ""
    rawTag = ""
    tagNameDone = false
    isEndTag = false

  template finishTag() =
    if not isEndTag:
      let kind = rawKind(tagBuf)
      if kind != enumText:
        state = kind
        rawTag = tagBuf
      else:
        state = enumText
    else:
      state = enumText
    tagBuf.setLen(0)
    tagNameDone = false
    isEndTag = false

  while i < html.len:
    case state
    of enumText:
      if html[i] == '<' and html[i ..< min(i + 4, html.len)] == "<!--":
        result.add "<!--"
        inc i, 4
        state = enumComment
      elif html[i] == '<' and i + 1 < html.len and html[i + 1] == '!':
        result.add html[i]
        inc i
        state = enumDeclaration
      elif html[i] == '<':
        isEndTag = i + 1 < html.len and html[i + 1] == '/'
        result.add html[i]
        inc i
        state = enumTag
      elif html[i] == '&':
        let (text, consumed) = normalizeRef(html, i, false)
        result.add text
        inc i, consumed
      else:
        result.add html[i]
        inc i
    of enumTag:
      if not tagNameDone:
        if html[i] in AsciiAlphaNumeric:
          tagBuf.add toLowerAscii(html[i])
        elif html[i] in AsciiWhitespace or html[i] in {'/', '>'}:
          tagNameDone = true
      case html[i]
      of '>':
        result.add html[i]
        inc i
        finishTag()
      of '=':
        result.add html[i]
        inc i
        state = enumAfterEquals
      of '\'', '"':
        quote = html[i]
        result.add html[i]
        inc i
        state = enumAttrQuoted
      else:
        result.add html[i]
        inc i
    of enumAfterEquals:
      case html[i]
      of '>':
        result.add html[i]
        inc i
        finishTag()
      of '\'', '"':
        quote = html[i]
        result.add html[i]
        inc i
        state = enumAttrQuoted
      else:
        if html[i] in AsciiWhitespace:
          result.add html[i]
          inc i
        else:
          if html[i] == '&':
            let (text, consumed) = normalizeRef(html, i, true)
            result.add text
            inc i, consumed
          else:
            result.add html[i]
            inc i
          state = enumAttrUnquoted
    of enumAttrQuoted:
      if html[i] == quote:
        result.add html[i]
        inc i
        state = enumTag
      elif html[i] == '&':
        let (text, consumed) = normalizeRef(html, i, true)
        result.add text
        inc i, consumed
      else:
        result.add html[i]
        inc i
    of enumAttrUnquoted:
      if html[i] in AsciiWhitespace:
        result.add html[i]
        inc i
        state = enumTag
      elif html[i] == '>':
        result.add html[i]
        inc i
        finishTag()
      elif html[i] == '&':
        let (text, consumed) = normalizeRef(html, i, true)
        result.add text
        inc i, consumed
      else:
        result.add html[i]
        inc i
    of enumRawText, enumRcdata:
      if endsRawTag(html, i, rawTag):
        result.add '<'
        inc i
        tagBuf.setLen(0)
        tagNameDone = false
        isEndTag = true
        state = enumTag
      elif html[i] == '\0':
        result.add "\uFFFD"
        inc i
      elif html[i] == '<':
        result.add "&lt;"
        inc i
      elif state == enumRcdata and html[i] == '&':
        let (text, consumed) = normalizeRef(html, i, false)
        result.add text
        inc i, consumed
      elif state == enumRawText and html[i] == '&':
        result.add "&amp;"
        inc i
      else:
        result.add html[i]
        inc i
    of enumPlaintext:
      if html[i] == '\0':
        result.add "\uFFFD"
        inc i
      elif html[i] == '<':
        result.add "&lt;"
        inc i
      elif html[i] == '&':
        result.add "&amp;"
        inc i
      else:
        result.add html[i]
        inc i
    of enumComment:
      if html[i ..< min(i + 3, html.len)] == "-->":
        result.add "-->"
        inc i, 3
        state = enumText
      else:
        result.add html[i]
        inc i
    of enumDeclaration:
      result.add html[i]
      inc i
      if html[i - 1] == '>': state = enumText
