$ ls -l '<scratch>/cleanpkg/_build/publish/Luna-Flow-rille-0.0.5.zip' | awk '{print $5}'; unzip -Z1 '<scratch>/cleanpkg/_build/publish/Luna-Flow-rille-0.0.5.zip' | wc -l | tr -d ' '
