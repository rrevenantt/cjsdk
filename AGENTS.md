# Cangjie SDK version manager

This is a Cangjie SDK version manager. It provides a convenient way to download, update, and switch between multiple versions of the Cangjie SDK.

## Project Structure

 - `src/`: Cangjie source code for the version manager
 - `cjpm.toml`: Cangjie cjpm project configuration
 - `README.md`: Project overview and usage instructions

## Key Features

 - Easy installation and switching of Cangjie SDK versions
 - `rustup`-like interface for managing SDK versions (`cjc +0.53 ...` to forward call to version 0.53)

## Common Commands

 - `cjpm build`: Compile the project
 - `cjpm run -- <args>`: Compile and run cjsdk without installing proxies. For example, `cjpm run -- show` will execute `cjsdk show` command.
 - `cjpm run -- install self`: Install cjsdk and proxies
 - `cjpm test --no-progress`: **ALWAYS** run tests with `--no-progress` to prevent progress updates wasting tokens.
 - `cjpm test --no-progress --filter="*"`: Use `--filter` to run specific tests. For example, `--filter="ParseVersionArgTests.*"` will run all tests in `ParseVersionArgTests` class, 

## Code Standards

 - Load `cangjie-coding` skill reference for writing Cangjie code.
 - Load `cangjie-std` skill reference for using Cangjie standard library features.
 - Load `cangjie-stdx` skill reference for using Cangjie stdx library features.

## Development workflow

After each step report the progress and next steps.

0. Ensure you are on the main branch and pull the latest changes from the remote repository before starting any new implementation. 
1. Figure out what exactly you should implement. If given an issue number use @commiter subagent to retrieve the details and discussion of the issue. If not given an issue number, ask the user for more details about what they want to implement and clarify any uncertainties before proceeding to the next step.
2. Create a plan for what to implement and how to implement. This should include a high-level overview of the approach, as well as any specific details that are relevant to the implementation.
3. Implement the code according to the plan. 
4. Test the implementation to ensure it works as expected. This should involve writing unit tests or integration tests. Use manual testing as last resort. If any issues are found during testing, debug and fix them until the implementation is working correctly.
5. Refactor and clean up the code if necessary to improve readability, maintainability, or performance.
6. Commit the code into a new branch with a clear and descriptive commit message that explains the changes made. If changes were made to the CI workflow file, use `gh act pull_request` to verify that it works correctly(Note: `act` installed via `gh` so it can be invoked only as `gh act` ). Then use @commiter subagent to create a pull request for the changes into main branch.
7. Ensure that CI was run successfully by fixing all the issues reported by @commiter subagent. When CI is successful, print PR url, report the progress and small summary of the everything being done.

If `gh` or `gh act` commands are not working, report the error and ask the user to install these tools before proceeding to the next steps.