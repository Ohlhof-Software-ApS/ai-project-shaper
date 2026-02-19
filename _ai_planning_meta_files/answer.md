# Squash Commits Explained

**Squashing** in Git is the process of combining multiple commits into a single, cohesive commit. It is a method of rewriting history to tidy up your timeline before sharing code with others.

## What does it mean?

Imagine you are writing a book. As you draft a chapter, you might scribble notes, cross out sentences, and fix spelling errors. These rough drafts are like your local development commits. "Squashing" is the act of typing up the final, clean version of that chapter. You discard the messy rough drafts and only keep the polished result.

## Where is it applied?

Squashing is rarely done on a shared public branch (like `main` or `master`) because rewriting history can cause conflicts for other developers. Instead, it is applied in these contexts:

1.  **Feature Branches:** Before merging a feature branch into the main codebase.
2.  **Pull Requests:** To consolidate "Work In Progress" (WIP) commits, typo fixes, and minor adjustments into one meaningful unit of work.
3.  **Local History Cleanup:** To organize your thoughts before pushing code to a remote repository.

---

## Concrete Example

### Scenario
You are tasked with updating the navigation bar on a website. During development, you make three small commits:

1.  `a1b2c3d` Update nav layout structure
2.  `e4f5g6h` Fix typo in css class
3.  `i7j8k9l` Add missing logo file

You want to merge this into the main branch, but you don't want the history to be cluttered with typo fixes. You want one clean commit named: **"Refactor navigation bar"**.

### Step 1: Interactive Rebase
You want to combine the last **3** commits. Run this command in your terminal:

```bash
git rebase -i HEAD~3
```

### Step 2: Configure the Squash
Your default text editor will open, displaying a list of your commits. It will look like this:

```text
pick a1b2c3d Update nav layout structure
pick e4f5g6h Fix typo in css class
pick i7j8k9l Add missing logo file
```

To squash them, you leave the top commit as `pick` (the base) and change the others to `squash` (or just `s`). This tells Git to melt these changes into the commit above them.

```text
pick a1b2c3d Update nav layout structure
squash e4f5g6h Fix typo in css class
squash i7j8k9l Add missing logo file
```

### Step 3: Finalize the Message
Save and close the file. Git will open the editor one last time to ask for the new commit message. You can delete the old messages and write your clean one:

```text
Refactor navigation bar
```

### Result
Your git log now shows a single, clean commit containing all the changes:

*   `m0n1o2p` Refactor navigation bar