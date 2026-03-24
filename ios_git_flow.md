### 2. iOS & Git Concept: How to make it work on an iPhone

You are absolutely right—since you are the sole developer and the repos are on GitHub, you can bypass traditional `git` completely on iOS. The `GitClient` currently relies on `Process.run('git', ...)`, which will crash on iOS because iOS sandboxes apps and has no underlying shell or `git` executable.

Here is how you can abstract and execute this seamlessly on your iPhone:

#### Step 1: Abstract the File System
Currently, paths are hardcoded (e.g., `/Users/frankohlhof/...`). 
*   Use the `path_provider` package: `getApplicationDocumentsDirectory()`.
*   On Mac, your app can continue targeting `/Users/...` by checking `if (Platform.isMacOS)`. On iOS, it routes everything to the local App Documents sandbox.

#### Step 2: Abstract `GitClient` into `SourceControlClient`
Create an interface for source control. 
*   **`MacGitClient`**: Implements the interface using your exact current `Process.run` logic.
*   **`IOSGitHubApiClient`**: Implements the interface by making HTTP requests directly to the GitHub REST API.

#### Step 3: The iOS GitHub Workflow
When you hit "Plan from Prompt" on your phone, here is what `IOSGitHubApiClient` does behind the scenes:

1.  **Download the Repo (Clone/Pull)**
    Instead of `git pull`, make an authenticated `GET` request to:
    `https://api.github.com/repos/{owner}/{repo}/zipball/dev`
    Download this zip file to your iOS Documents directory and extract it (using the `archive` package). Boom—you now have a local, perfectly up-to-date copy of your codebase to run your AI orchestration against.

2.  **Create a Branch**
    Instead of `git checkout -b ai/feature`, query the SHA of the latest commit on `dev`, then make a `POST` request to `https://api.github.com/repos/{owner}/{repo}/git/refs` with the new branch name and that SHA.

3.  **Local AI Execution**
    Your orchestration loop runs exactly as it does now! It reads the extracted `.dart` files from the iOS Documents folder, the AI plans tasks, and the app writes the updated code back to those local files.

4.  **Commit and Push (The Magic Part)**
    Instead of `git commit` and `git push`, you use the GitHub API to construct a commit remotely:
    *   **Blobs:** For every file the AI changed locally, read the file and `POST` it to the GitHub `/git/blobs` endpoint. GitHub returns a `sha` for each file.
    *   **Tree:** `POST` to `/git/trees` passing the base tree SHA and the new blob SHAs you just created.
    *   **Commit:** `POST` to `/git/commits` with your commit message, pointing to the new Tree SHA and the parent Commit SHA.
    *   **Update Ref:** `PATCH` the branch reference `/git/refs/heads/ai/feature` to point to the new Commit SHA.

**Summary:** By treating the GitHub REST API as your "Git executable" on iOS, you can download zipped snapshots, let the AI modify them locally in the app's sandbox, and push the diffs back as raw API commits. No CLI required!