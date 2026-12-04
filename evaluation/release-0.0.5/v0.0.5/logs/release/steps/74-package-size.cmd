$ (cd <repo>) sh -c ls -l '<repo>/_build/publish/Luna-Flow-rille-0.0.5.zip' | awk '{print $5}'; unzip -Z1 '<repo>/_build/publish/Luna-Flow-rille-0.0.5.zip' | wc -l
