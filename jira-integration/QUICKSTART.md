# Quick Start Guide - JIRA Integration

Get started with JIRA integration in **3 minutes**.

## Step 1: Install the Skill (30 seconds)

```bash
# Copy skill to your Claude Code skills directory
cp -r jira-integration ~/.claude/skills/
```

## Step 2: Configure Credentials (2 minutes)

Create or edit `~/.claude/settings.json`:

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-personal-access-token"
    }
  }
}
```

**Replace**:
- `https://jira.your-company.com` with your JIRA URL
- `your-username` with your JIRA username
- `your-personal-access-token` with your Personal Access Token

### Get Your Personal Access Token

1. Log in to your JIRA instance
2. Navigate to: Profile → Settings → Personal Access Tokens (or Security → API Tokens)
3. Click "Create token"
4. Copy the generated token

### Secure Your File

```bash
chmod 600 ~/.claude/settings.json
```

## Step 3: Test It (30 seconds)

Open Claude Code and try:

```
"Show me open issues in project ABC"
```

Replace `ABC` with your actual project key.

## Common First Queries

```
"Find all bugs in project OTA"
"Show issues assigned to me"
"List high priority issues"
"Create a task in project ABC: Update documentation"
```

## Need Help?

- Read the full [README.md](README.md)
- Check [SKILL.md](SKILL.md) for detailed examples
- Review [example-usage.py](example-usage.py) for Python API

---

**That's it!** You're ready to use JIRA with Claude Code.
