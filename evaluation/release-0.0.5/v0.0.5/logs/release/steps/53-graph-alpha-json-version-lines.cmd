$ (cd <repo>) sh -c diff '<scratch>/release-norm/old' '<scratch>/release-norm/new' | grep -c '^[<>]' || true
