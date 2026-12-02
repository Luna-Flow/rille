// The commit checked out at a module's root, read from the files of git
// (`.git`, `HEAD`, refs, `packed-refs`); git itself is not run. The text
// parts are pure; `module_commit` is the only one that reads files.

///|
/// What reading a file gave.
priv enum FileRead {
  Text(String)
  /// The file does not exist (or cannot be read for a reason other than a
  /// denial).
  Missing
  /// Reading was denied: by the file system or by a sandbox policy.
  Denied
}

///|
fn FileRead::text(self : FileRead) -> String? {
  match self {
    Text(t) => Some(t)
    Missing | Denied => None
  }
}

///|
/// `dir/name`, without a doubled `/` after the root directory.
fn join_path(dir : String, name : String) -> String {
  if dir.has_suffix("/") {
    dir + name
  } else {
    dir + "/" + name
  }
}

///|
/// What `HEAD` holds.
priv enum Head {
  /// A detached `HEAD`: the commit itself.
  Detached(String)
  /// `ref: refs/heads/main`: the ref that holds the commit.
  Symbolic(String)
}

///|
/// Whether `text` is a full commit hash: 40 (SHA-1) or 64 (SHA-256)
/// lowercase hexadecimal digits.
fn is_commit_hash(text : StringView) -> Bool {
  (text.length() == 40 || text.length() == 64) &&
  text.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))
}

///|
/// The content of a `HEAD` file.
fn parse_head(text : String) -> Head? {
  let line = text.trim()
  if line.has_prefix("ref: ") {
    let name = line.clamped_view(start=5).trim().to_owned()
    if name == "" {
      None
    } else {
      Some(Symbolic(name))
    }
  } else if is_commit_hash(line) {
    Some(Detached(line.to_owned()))
  } else {
    None
  }
}

///|
/// The git directory that a `.git` file (`gitdir: <path>`) of the directory
/// `dir` points to: a worktree or a submodule.
fn gitdir_from_file(text : String, dir : String) -> String? {
  let line = text.trim()
  guard line.has_prefix("gitdir: ") else { return None }
  let path = line.clamped_view(start=8).trim().to_owned()
  if path == "" {
    None
  } else if path.has_prefix("/") {
    Some(path)
  } else {
    Some(join_path(dir, path))
  }
}

///|
/// The commit of `name` in a `packed-refs` text (`<hash> <ref>` lines; the
/// `^<hash>` lines of peeled tags have no ref and are skipped).
fn packed_ref(text : String, name : String) -> String? {
  for line in text.split("\n") {
    let line = line.trim()
    if line.has_prefix("#") {
      continue
    }
    match line.find(" ") {
      Some(i) => {
        let hash = line.clamped_view(end=i)
        let ref_name = line.clamped_view(start=i + 1).trim()
        if ref_name == name && is_commit_hash(hash) {
          return Some(hash.to_owned())
        }
      }
      None => ()
    }
  }
  None
}

///|
/// The directory `dir` and the directories above it, as far as its path
/// names them: `a/b`, then `a`, then `.`; `/x/y`, then `/x`, then `/`.
fn dirs_upward(dir : String) -> Array[String] {
  let mut d = dir
  while d.length() > 1 && d.has_suffix("/") {
    d = d.clamped_view(end=d.length() - 1).to_owned()
  }
  let out = [d]
  while true {
    match d.rev_find("/") {
      Some(0) => {
        if d != "/" {
          out.push("/")
        }
        break
      }
      Some(i) => {
        d = d.clamped_view(end=i).to_owned()
        out.push(d)
      }
      None => {
        if d != "." && d != ".." && !d.has_suffix("/..") {
          out.push(".")
        }
        break
      }
    }
  }
  out
}

///|
/// The commit of the ref `name` in the git directory `gitdir`, whose shared
/// refs are in `common`: a loose ref of the worktree, a loose shared ref,
/// then `packed-refs`.
fn ref_commit(
  read : (String) -> FileRead,
  gitdir : String,
  common : String,
  name : String,
) -> String? {
  for dir in [gitdir, common] {
    match read(dir + "/" + name).text() {
      Some(text) => {
        let line = text.trim()
        if is_commit_hash(line) {
          return Some(line.to_owned())
        }
      }
      None => ()
    }
  }
  match read(common + "/packed-refs").text() {
    Some(text) => packed_ref(text, name)
    None => None
  }
}

///|
/// The commit checked out at `root` or at the nearest directory above it
/// that has a `.git`: `Unknown` with the reason when there is none, when
/// reading a `.git` is denied (the search stops there), or when `HEAD`
/// names a ref without a commit. Only files are read. This reports `HEAD`
/// only; it does not verify worktree cleanliness, which callers must not
/// infer from a known `HEAD`.
fn module_commit(root : String) -> @graph.Commit {
  commit_at(root, read_file)
}

///|
/// `module_commit` with the file reader `read`.
fn commit_at(root : String, read : (String) -> FileRead) -> @graph.Commit {
  for dir in dirs_upward(root) {
    let dot_git = join_path(dir, ".git")
    let gitdir = match read(dot_git + "/HEAD") {
      Text(_) => dot_git
      Denied =>
        return Unknown(
          reason="reading \{dot_git} is denied (under moonrun or moonx, the policy must allow reading it)",
        )
      Missing =>
        match read(dot_git) {
          Text(text) =>
            match gitdir_from_file(text, dir) {
              Some(g) => g
              None => continue
            }
          Denied =>
            return Unknown(
              reason="reading \{dot_git} is denied (under moonrun or moonx, the policy must allow reading it)",
            )
          Missing => continue
        }
    }
    guard read(gitdir + "/HEAD").text() is Some(head_text) else {
      return Unknown(reason="cannot read \{gitdir}/HEAD")
    }
    let common = match read(gitdir + "/commondir").text() {
      Some(text) => {
        let path = text.trim().to_owned()
        if path.has_prefix("/") {
          path
        } else {
          gitdir + "/" + path
        }
      }
      None => gitdir
    }
    return match parse_head(head_text) {
      Some(Detached(hash)) => Known(hash)
      Some(Symbolic(name)) =>
        match ref_commit(read, gitdir, common, name) {
          Some(hash) => Known(hash)
          None =>
            Unknown(reason="HEAD names \{name}, whose commit cannot be read")
        }
      None => Unknown(reason="\{gitdir}/HEAD has an unknown form")
    }
  }
  Unknown(reason="no git checkout at or above \{root}")
}
