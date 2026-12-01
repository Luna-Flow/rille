# syntax API

## Purpose

`syntax` is the only package of rille that imports the MoonBit parser
(`moonbitlang/parser` 0.4.9). It turns what the parser returns into rille's
own values with `Span`s, so that no other layer sees a parser type and a
parser upgrade touches this package only. In this version it reports the
parser's diagnostics; the view of functions and expressions that the walker
reads comes with the walker.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/syntax",
}
```

## Diagnostics

### `Diagnostic`

A report of the parser.

```mbti
pub(all) struct Diagnostic {
  span : @source.Span
  message : String
}
```

### `diagnostics`

```mbti
pub fn diagnostics(@source.SourceFile) -> Array[Diagnostic]
```

Parses the file and returns the parser's reports in its order; an empty
array means the file parsed cleanly.

```moonbit
test "a clean file" {
  let file : @source.SourceFile = { path: "a.mbt", text: "fn f() -> Int { 1 }\n" }
  assert_eq(@syntax.diagnostics(file).length(), 0)
}
```

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/syntax"

import {
  "Luna-Flow/rille/source",
  "moonbitlang/core/debug",
}

// Values
pub fn diagnostics(@source.SourceFile) -> Array[Diagnostic]

// Errors

// Types and methods
#derive(Eq, @debug.Debug)
pub(all) struct Diagnostic {
  span : @source.Span
  message : String
}

// Type aliases

// Traits
```
<!-- generated-api-end -->
