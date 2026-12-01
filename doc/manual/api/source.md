# source API

## Purpose

`source` is the vocabulary every layer of rille shares: a source file and a
span in it. It has no dependencies and no behaviour beyond printing a
position; the [design](../design/source.md) says why it is a package of its
own.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/source",
}
```

## Files and spans

### `SourceFile`

A source file: its path as it appears in spans, and its text.

```mbti
pub(all) struct SourceFile {
  path : String
  text : String
}
```

### `Span`

A range of source text.

```mbti
pub(all) struct Span {
  file : String
  start_line : Int
  start_col : Int
  end_line : Int
  end_col : Int
}
```

Lines and columns start at 1 and columns count Unicode code points (what
the MoonBit parser counts); the end is the position after the last
character.

### `Span::start_text`

```mbti
pub fn Span::start_text(Self) -> String
```

The start as `file:line:col`, the form editors and terminals link to.

```moonbit
test "start text" {
  let span : @source.Span = { file: "src/a.mbt", start_line: 12, start_col: 3, end_line: 14, end_col: 1 }
  inspect(span.start_text(), content="src/a.mbt:12:3")
}
```

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/source"

import {
  "moonbitlang/core/debug",
}

// Values

// Errors

// Types and methods
#derive(Eq, @debug.Debug)
pub(all) struct SourceFile {
  path : String
  text : String
}

#derive(Eq, Hash, @debug.Debug)
pub(all) struct Span {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}
pub fn Span::start_text(Self) -> String

// Type aliases

// Traits
```
<!-- generated-api-end -->
