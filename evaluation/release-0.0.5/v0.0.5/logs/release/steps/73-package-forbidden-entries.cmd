$ (cd <repo>) sh -c unzip -Z1 '<repo>/_build/publish/Luna-Flow-rille-0.0.5.zip' | grep -E '(^|/)(_build|\.mooncakes|\.git|target)/|credentials|\.env$|\.DS_Store' && exit 1 || exit 0
