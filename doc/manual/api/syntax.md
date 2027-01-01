# syntax API

## Purpose

`syntax` is the only package of rille that imports the MoonBit parser
(`moonbitlang/parser` 0.4.11). It turns what the parser returns into rille's
own values with `Span`s, so that no other layer sees a parser type and a
parser upgrade touches this package only. It gives two things: the parser's
diagnostics, and rille's view of a file, the functions, record types and
`using` items with their bodies reduced to what decides the flow.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/syntax",
}
```

## Parsing

### `parse`

```mbti
pub fn parse(@source.SourceFile) -> ParsedFile
```

Parses a file and returns its view and the parser's reports.

### `ParsedFile`

```mbti
pub(all) struct ParsedFile {
  path : String
  items : Array[Item]
  diagnostics : Array[Diagnostic]
}
```

## The view of a file

### `Item`

```mbti
pub(all) enum Item {
  Function(FunctionDef)
  Record(name~ : String, fields~ : Array[(String, TypeName)], target_gate~ : TargetGate)
  UsingValue(package_alias~ : String, local_name~ : String, name~ : String, target_gate~ : TargetGate)
  UsingType(package_alias~ : String, local_name~ : String, name~ : String, target_gate~ : TargetGate)
}
```

The top-level items the resolver needs, in source order: functions and
methods; record types with the fields whose type is written as a name;
`using @alias { name as local_name }` for values and types. Each carries its
`#cfg` target condition. Other items are left out.

### `FunctionDef`, `Owner`, `Body`

```mbti
pub(all) struct FunctionDef {
  owner : Owner
  name : String
  params : Array[Binder]
  body : Body
  span : @source.Span
}
pub(all) enum Owner {
  Free
  Inherent(TypeName)
  TraitImpl(TypeName)
}
pub(all) enum Body {
  Code(Expr)
  Extern
}
```

`Owner` says how the function is defined: `fn name`, `fn T::name`, or
`impl Trait for T with name`. A parameter `self` without a written type gets
the owner's type. `Extern` is an `extern` stub.

### `TypeName`, `Binder`

```mbti
pub(all) struct TypeName {
  package_alias : String?
  name : String
}
pub(all) struct Binder {
  name : String
  written_type : TypeName?
}
```

A type as written (`T` or `@alias.T`; type arguments are dropped) and a name
bound by a parameter, a `let` or a pattern with its type when the source
writes one as a type name.

### `Expr`

An expression reduced to what decides the flow.

```mbti
pub(all) enum Expr {
  If(cond~ : Expr, cond_text~ : String, then_~ : Expr, else_~ : Expr?, span~ : @source.Span)
  Guard(cond~ : Expr, cond_text~ : String, binders~ : Array[Binder], otherwise~ : Expr?, rest~ : Expr, span~ : @source.Span)
  Match(scrutinee~ : Expr, scrutinee_text~ : String, arms~ : Array[Arm], span~ : @source.Span)
  While(cond~ : Expr, cond_text~ : String, body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  For(init~ : Array[(Binder, Expr)], cond~ : Guarded?, update~ : Array[Expr], body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  ForIn(binders~ : Array[Binder], binders_text~ : String, iterable~ : Expr, iterable_text~ : String, body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  Try(body~ : Expr, handlers~ : Array[Arm], else_arms~ : Array[Arm], span~ : @source.Span)
  Return(value~ : Guarded?, span~ : @source.Span)
  Raise(value~ : Expr, value_text~ : String, span~ : @source.Span)
  Call(callee~ : Callee, callee_text~ : String, args~ : Array[Guarded], span~ : @source.Span)
  Let(binders~ : Array[Binder], value~ : Expr, body~ : Expr)
  LocalFns(names~ : Array[(String, @source.Span)], body~ : Expr)
  Closure(text~ : String, span~ : @source.Span)
  Steps(Array[Expr])
}
```

Each variant that rille draws has its text as written and its span.
`Guard`'s `rest` is the remainder of the block, with the names of an `is`
pattern in the condition in scope; `Let` and `LocalFns` likewise scope
their `body`. A constructor applied to arguments, an operator, a field
access, a literal or any other expression becomes `Steps` of its parts in
evaluation order. `x |> f(a)` is the call `f(x, a)`.

### `Callee`

```mbti
pub(all) enum Callee {
  Name(String)
  Qualified(package_alias~ : String, name~ : String)
  TypeMethod(TypeName, method_name~ : String)
  Method(receiver~ : Expr, receiver_path~ : Array[String], method_name~ : String)
  Value(Expr)
}
```

`receiver_path` is the receiver when it is a name followed by fields
(`a.lo_.is_zero()` gives `["a", "lo_"]`), else empty.

### `Arm`, `Guarded`

```mbti
pub(all) struct Arm {
  pattern : String
  binders : Array[Binder]
  arm_guard : Guarded?
  body : Expr
  span : @source.Span
}
pub(all) struct Guarded {
  expr : Expr
  text : String
  span : @source.Span
}
```

An arm of a `match` or a handler of a `try`, and an expression together
with its text and its span (the span gives an arm guard its line).

```moonbit
test "the view of an if" {
  let file : @source.SourceFile = {
    path: "a.mbt",
    text: "fn f(x : Int) -> Int { if x > 0 { 1 } else { 0 } }\n",
  }
  guard @syntax.parse(file).items is [Function({ body: Code(If(cond_text~, ..)), .. })] else {
    fail("no if")
  }
  inspect(cond_text, content="x > 0")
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

pub fn parse(@source.SourceFile) -> ParsedFile

// Errors

// Types and methods
#derive(@debug.Debug)
pub(all) struct Arm {
  pattern : String
  binders : Array[Binder]
  arm_guard : Guarded?
  body : Expr
  span : @source.Span
}

#derive(Eq, @debug.Debug)
pub(all) struct Binder {
  name : String
  written_type : TypeName?
}

#derive(@debug.Debug)
pub(all) enum Body {
  Code(Expr)
  Extern
}

#derive(@debug.Debug)
pub(all) enum Callee {
  Name(String)
  Qualified(package_alias~ : String, name~ : String)
  TypeMethod(TypeName, method_name~ : String)
  Method(receiver~ : Expr, receiver_path~ : Array[String], method_name~ : String)
  Value(Expr)
}

#derive(Eq, @debug.Debug)
pub(all) struct Diagnostic {
  span : @source.Span
  message : String
}

#derive(@debug.Debug)
pub(all) enum Expr {
  If(cond~ : Expr, cond_text~ : String, then_~ : Expr, else_~ : Expr?, span~ : @source.Span)
  Guard(cond~ : Expr, cond_text~ : String, binders~ : Array[Binder], otherwise~ : Expr?, rest~ : Expr, span~ : @source.Span)
  Match(scrutinee~ : Expr, scrutinee_text~ : String, arms~ : Array[Arm], span~ : @source.Span)
  While(cond~ : Expr, cond_text~ : String, body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  For(init~ : Array[(Binder, Expr)], cond~ : Guarded?, update~ : Array[Expr], body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  ForIn(binders~ : Array[Binder], binders_text~ : String, iterable~ : Expr, iterable_text~ : String, body~ : Expr, else_~ : Expr?, span~ : @source.Span)
  Try(body~ : Expr, handlers~ : Array[Arm], else_arms~ : Array[Arm], span~ : @source.Span)
  Return(value~ : Guarded?, span~ : @source.Span)
  Raise(value~ : Expr, value_text~ : String, span~ : @source.Span)
  Call(callee~ : Callee, callee_text~ : String, args~ : Array[Guarded], span~ : @source.Span)
  Let(binders~ : Array[Binder], value~ : Expr, body~ : Expr)
  LocalFns(names~ : Array[(String, @source.Span)], body~ : Expr)
  Closure(text~ : String, span~ : @source.Span)
  Steps(Array[Expr])
}

#derive(@debug.Debug)
pub(all) struct FunctionDef {
  owner : Owner
  name : String
  params : Array[Binder]
  body : Body
  span : @source.Span
}

#derive(@debug.Debug)
pub(all) struct Guarded {
  expr : Expr
  text : String
  span : @source.Span
}

#derive(@debug.Debug)
pub(all) enum Item {
  Function(FunctionDef)
  Record(name~ : String, fields~ : Array[(String, TypeName)], target_gate~ : TargetGate)
  UsingValue(package_alias~ : String, local_name~ : String, name~ : String, target_gate~ : TargetGate)
  UsingType(package_alias~ : String, local_name~ : String, name~ : String, target_gate~ : TargetGate)
}

#derive(Eq, @debug.Debug)
pub(all) enum Owner {
  Free
  Inherent(TypeName)
  TraitImpl(TypeName)
}

#derive(@debug.Debug)
pub(all) struct ParsedFile {
  path : String
  items : Array[Item]
  diagnostics : Array[Diagnostic]
}

#derive(Eq, @debug.Debug)
pub(all) struct TypeName {
  package_alias : String?
  name : String
}

// Type aliases

// Traits
```
<!-- generated-api-end -->
