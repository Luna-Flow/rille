// Reading a checkout's commit from git's files. The file systems are maps
// written by hand from the layouts git documents (gitrepository-layout).

///|
fn files(entries : Array[(String, String)]) -> (String) -> FileRead {
  let m = Map::from_array(entries)
  path => {
    match m.get(path) {
      Some(text) => Text(text)
      None => Missing
    }
  }
}

///|
let hash_a : String = "0123456789abcdef0123456789abcdef01234567"

///|
let hash_b : String = "89abcdef0123456789abcdef0123456789abcdef"

///|
// oracle: A
test "HEAD, gitdir files and packed refs" {
  assert_true(
    parse_head("ref: refs/heads/main\n") is Some(Symbolic("refs/heads/main")),
  )
  assert_true(parse_head(hash_a + "\n") is Some(Detached(h)) && h == hash_a)
  assert_true(parse_head("ref: \n") is None)
  assert_true(parse_head("0123") is None)
  assert_true(parse_head(hash_a.to_upper()) is None)
  assert_eq(
    gitdir_from_file("gitdir: /r/.git/worktrees/w\n", "/w"),
    Some("/r/.git/worktrees/w"),
  )
  assert_eq(gitdir_from_file("gitdir: ../r/.git\n", "/w"), Some("/w/../r/.git"))
  assert_eq(gitdir_from_file("nonsense", "/w"), None)
  let packed = "# pack-refs with: peeled fully-peeled sorted\n\{hash_a} refs/heads/main\n^\{hash_b}\n\{hash_b} refs/tags/v1\n"
  assert_eq(packed_ref(packed, "refs/heads/main"), Some(hash_a))
  assert_eq(packed_ref(packed, "refs/tags/v1"), Some(hash_b))
  assert_eq(packed_ref(packed, "refs/heads/dev"), None)
}

///|
// oracle: A
test "directories upward" {
  inspect(dirs_upward("/a/b/").join(" "), content="/a/b /a /")
  inspect(dirs_upward("a/b").join(" "), content="a/b a .")
  inspect(dirs_upward(".").join(" "), content=".")
  inspect(dirs_upward("../x").join(" "), content="../x ..")
}

///|
// oracle: A
test "the commit of a checkout" {
  // a plain checkout above the module root, ref loose
  assert_eq(
    commit_at(
      "/r/library",
      files([
        ("/r/.git/HEAD", "ref: refs/heads/main\n"),
        ("/r/.git/refs/heads/main", hash_a + "\n"),
      ]),
    ),
    Known(hash_a),
  )
  // a worktree: `.git` is a file, refs are in the common directory, packed
  assert_eq(
    commit_at(
      "/w/library",
      files([
        ("/w/.git", "gitdir: /r/.git/worktrees/w\n"),
        ("/r/.git/worktrees/w/HEAD", "ref: refs/heads/topic\n"),
        ("/r/.git/worktrees/w/commondir", "../..\n"),
        (
          "/r/.git/worktrees/w/../../packed-refs",
          "\{hash_b} refs/heads/topic\n",
        ),
      ]),
    ),
    Known(hash_b),
  )
  // a worktree whose ref is loose in the common directory
  assert_eq(
    commit_at(
      "/w",
      files([
        ("/w/.git", "gitdir: /r/.git/worktrees/w\n"),
        ("/r/.git/worktrees/w/HEAD", "ref: refs/heads/topic\n"),
        ("/r/.git/worktrees/w/commondir", "/r/.git\n"),
        ("/r/.git/refs/heads/topic", hash_a + "\n"),
      ]),
    ),
    Known(hash_a),
  )
  // a plain checkout whose refs are packed
  assert_eq(
    commit_at(
      "/r",
      files([
        ("/r/.git/HEAD", "ref: refs/heads/main\n"),
        ("/r/.git/packed-refs", "\{hash_b} refs/heads/main\n"),
      ]),
    ),
    Known(hash_b),
  )
  // detached
  assert_eq(commit_at("m", files([("m/.git/HEAD", hash_a)])), Known(hash_a))
  // the nearest checkout wins
  assert_eq(
    commit_at(
      "/r/sub",
      files([("/r/sub/.git/HEAD", hash_b), ("/r/.git/HEAD", hash_a)]),
    ),
    Known(hash_b),
  )
  // a branch without a commit, and no checkout at all
  assert_true(
    commit_at("/r", files([("/r/.git/HEAD", "ref: refs/heads/new\n")]))
    is Unknown(reason~) &&
    reason == "HEAD names refs/heads/new, whose commit cannot be read",
  )
  assert_true(
    commit_at("/x/y", files([])) is Unknown(reason~) &&
    reason == "no git checkout at or above /x/y",
  )
  // a denied `.git` stops the search: the checkout above it is not read
  let denied = (path : String) => {
    match path {
      "/r/m/.git/HEAD" | "/r/m/.git" => Missing
      "/r/.git/HEAD" => Denied
      _ => Text(hash_a)
    }
  }
  assert_true(
    commit_at("/r/m", denied) is Unknown(reason~) &&
    reason.has_prefix("reading /r/.git is denied"),
  )
  // the root directory is joined without a doubled slash
  assert_eq(commit_at("/x", files([("/.git/HEAD", hash_a)])), Known(hash_a))
}
