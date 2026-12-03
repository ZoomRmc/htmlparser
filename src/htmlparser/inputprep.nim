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
## The scan only tracks tags, comments, declarations and attribute values.
## It does not build a tree or change raw-text handling.

import std/unicode
import ./entitylookup

type PrepState = enum
  enumText, enumTag, enumAfterEquals, enumAttrQuoted, enumAttrUnquoted,
  enumComment, enumDeclaration
const
  AsciiAlphaNumeric = {'A'..'Z', 'a'..'z', '0'..'9'}
  AsciiWhitespace = {' ', '\t', '\L', '\c', '\f'}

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
  ## Rewrites character references that `std/parsexml` would drop or reject.
  var
    i = 0
    state = enumText
    quote = '\0'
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
      case html[i]
      of '>':
        result.add html[i]
        inc i
        state = enumText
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
        state = enumText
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
        state = enumText
      elif html[i] == '&':
        let (text, consumed) = normalizeRef(html, i, true)
        result.add text
        inc i, consumed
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
