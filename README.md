# cjsdk

Cangjie SDK version manager. Convenient tool for easy updating and switching between multiple versions of Cangjie SDK.

## installation

Currently you need existing Cangjie SDK installed.

```bash
git clone --depth=1 <this git repo url>
cd cjsdk
cjpm run --run-args="install self"
```

Now `cjsdk` should be available in path. Might require sourcing ~/.profile 

## Usage

Install cangjie sdk version
```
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

Execute binary that was previously built with corresponding sdk:
```
cjc +0.53 main.cj -o main
cjsdk run +0.53 ./main
```

