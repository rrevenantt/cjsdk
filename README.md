# cjsdk

Cangjie SDK version manager. Convenient tool for easy downloading,updating and switching between multiple versions of Cangjie SDK.

Forget about `envsetup.sh`.

## installation

Currently you need existing Cangjie SDK with stdx installed.

```bash
git clone --depth=1 <this git repo url>
cd cjsdk
cjpm run -- install self
```

It installs cjsdk and all proxies into the `~/.local/bin` folder.

Now `cjsdk` and all Cangjie sdk tools should be available in PATH for new terminals. 
Do `source ~/.profile` to make it available for your current terminal.

## Usage

Install latest available nightly version of Cangjie sdk and stdx
```bash
cjsdk install nightly           # install 
cjsdk install --update nightly  # update, if some nightly version is already installed
```

Install nightly version for a specific date. If installed version is the latest installed version then `nightly` version shorthand will point there.
```bash
cjsdk install nightly-2026-01-15  # install
cjpm +nightly-2026-01-15 run      # use
```


Install specific cangjie sdk version
```bash
cjsdk install --name=0.53 <url to download 0.53.3 sdk>
cjsdk install --name=0.53 <local path to sdk tar archive>
cjsdk install --name=0.53 <local path to sdk directory>
```

Select Cangjie SDK version:

For single command
```
> cjc +0.53 --verison
Cangjie Compiler: 0.53.3
```

For all commands of user
```
> cjsdk default 0.53
> cjc --verison
Cangjie Compiler: 0.53.3
```

For current terminal
```
> export CJ_DEFAULT_SDK=0.53
> cjc --verison
Cangjie Compiler: 0.53.3
```

Directly execute binary that was previously built with corresponding sdk:
```
cjc +0.53 main.cj -o main
cjsdk run +0.53 ./main
```

Or if cjpm is used, then just regular cjpm commands can be used
```
cjpm +nightly run
```

