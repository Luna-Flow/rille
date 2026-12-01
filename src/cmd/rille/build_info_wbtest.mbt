///|
// oracle: B (rille's own moon.mod, read from the module root, against the
// constant in the source)
test "the version is the one of moon.mod" {
  let text = @fs.read_file_to_string("moon.mod")
  assert_eq(@config.module_info(text).version, Some(rille_version))
}

///|
// oracle: B (the checkout's HEAD, read from git's files)
test "a stamped commit is the checkout's HEAD" {
  // In the repository nothing is stamped. A build stamped by
  // scripts/stamp-build-commit.sh is tested in the checkout it was stamped
  // in; a stamped file committed by mistake no longer names HEAD.
  match (build_commit, module_commit(".")) {
    (None, _) => ()
    (Some(stamped), Known(head)) => assert_eq(stamped, head)
    (Some(_), Unknown(..)) => ()
  }
}

///|
// oracle: A
test "version text" {
  let expected = match build_commit {
    Some(hash) => "rille \{rille_version} (commit \{hash})"
    None =>
      "rille \{rille_version} (commit unknown: not embedded: built from a source checkout)"
  }
  assert_eq(version_text(), expected)
}
