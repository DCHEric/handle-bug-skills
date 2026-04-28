---
name: jira-integration
description: Use when user needs to access JIRA/Confluence via REST APIs with credentials from Claude Code settings, for querying issues, creating tickets, updating status, or reading Confluence pages
---

# JIRA and Confluence Integration

## Overview

Access JIRA and Confluence systems via REST API using Personal Access Token (PAT) configured in Claude Code settings. Provides unified interface for issue management, project queries, and documentation access.

**CRITICAL: Always use `~/.claude/settings.json` for credentials. Never create project-local .env files, config files, or setup scripts for JIRA credentials.**

## When to Use

**Use this skill when:**
- User asks to query, create, or update JIRA issues
- Need to access Confluence documentation
- User mentions JIRA project keys, issue numbers, or workflows
- User wants to integrate JIRA data into other workflows

**Don't use when:**
- User is setting up credentials for the first time (guide them to add settings)
- REST API is unavailable (network/authentication issues)

## Configuration

User credentials are stored in Claude Code settings at `~/.claude/settings.json`:

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.example.com",
      "username": "user@company.com",
      "personalAccessToken": "your-personal-access-token",
      "confluenceUrl": "https://confluence.example.com"
    }
  }
}
```

**Never hardcode credentials in scripts or code files.**

## Quick Reference

| Operation | JIRA Endpoint | Method |
|-----------|---------------|--------|
| Search issues | `/rest/api/2/search?jql={query}` | GET |
| Get issue | `/rest/api/2/issue/{key}` | GET |
| Create issue | `/rest/api/2/issue` | POST |
| Get transitions | `/rest/api/2/issue/{key}/transitions` | GET |
| Update status | `/rest/api/2/issue/{key}/transitions` | POST |
| Add comment | `/rest/api/2/issue/{key}/comment` | POST |
| List projects | `/rest/api/2/project` | GET |

| Operation | Confluence Endpoint | Method |
|-----------|---------------------|--------|
| Get page | `/rest/api/content/{id}?expand=body.storage` | GET |
| Search pages | `/rest/api/content/search?cql={query}` | GET |

## Implementation Pattern

### 1. Load Credentials from Settings

```python
import json
import os

def load_jira_config():
    """Load JIRA credentials from Claude Code settings."""
    settings_path = os.path.expanduser("~/.claude/settings.json")

    if not os.path.exists(settings_path):
        raise FileNotFoundError(
            "Claude Code settings not found. Please configure JIRA credentials:\n"
            "Add to ~/.claude/settings.json:\n"
            '{\n'
            '  "plugins": {\n'
            '    "jira-integration": {\n'
            '      "baseUrl": "https://jira.example.com",\n'
            '      "username": "user@company.com",\n'
            '      "personalAccessToken": "your-personal-access-token"\n'
            '    }\n'
            '  }\n'
            '}'
        )

    with open(settings_path, 'r') as f:
        settings = json.load(f)

    jira_config = settings.get('plugins', {}).get('jira-integration', {})

    required_fields = ['baseUrl', 'username', 'personalAccessToken']
    missing = [f for f in required_fields if f not in jira_config]

    if missing:
        raise ValueError(f"Missing JIRA configuration: {', '.join(missing)}")

    return jira_config
```

### 2. Create Reusable Client

```python
import requests

class JiraClient:
    """Simple JIRA REST API client using Personal Access Token from settings."""

    def __init__(self):
        config = load_jira_config()
        self.base_url = config['baseUrl'].rstrip('/')
        self.pat = config['personalAccessToken']

        # Create Bearer Auth header
        self.headers = {
            'Authorization': f'Bearer {self.pat}',
            'Content-Type': 'application/json'
        }

    def search_issues(self, jql, max_results=50):
        """Search issues using JQL."""
        url = f"{self.base_url}/rest/api/2/search"
        params = {'jql': jql, 'maxResults': max_results}
        response = requests.get(url, headers=self.headers, params=params)
        response.raise_for_status()
        return response.json()

    def get_issue(self, issue_key):
        """Get issue details by key."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()

    def create_issue(self, project_key, summary, description, issue_type="Task"):
        """Create a new issue."""
        url = f"{self.base_url}/rest/api/2/issue"
        data = {
            "fields": {
                "project": {"key": project_key},
                "summary": summary,
                "description": description,
                "issuetype": {"name": issue_type}
            }
        }
        response = requests.post(url, headers=self.headers, json=data)
        response.raise_for_status()
        return response.json()

    def get_transitions(self, issue_key):
        """Get available transitions for an issue."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}/transitions"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()

    def transition_issue(self, issue_key, transition_id, comment=None):
        """Update issue status via transition."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}/transitions"
        data = {"transition": {"id": transition_id}}

        if comment:
            data["update"] = {
                "comment": [{"add": {"body": comment}}]
            }

        response = requests.post(url, headers=self.headers, json=data)
        response.raise_for_status()
        return response.status_code == 204
```

### 3. Usage Example

```python
# Initialize client (reads from ~/.claude/settings.json)
jira = JiraClient()

# Search issues
results = jira.search_issues("project = DEMO AND status = Open")
for issue in results['issues']:
    print(f"{issue['key']}: {issue['fields']['summary']}")

# Get specific issue
issue = jira.get_issue("DEMO-123")
print(issue['fields']['description'])

# Create issue
new_issue = jira.create_issue(
    project_key="DEMO",
    summary="Integration test from Claude Code",
    description="Created via REST API"
)
print(f"Created: {new_issue['key']}")

# Update status (two-step workflow)
transitions = jira.get_transitions("DEMO-123")
print("Available transitions:")
for t in transitions['transitions']:
    print(f"  {t['id']}: {t['name']}")

# Execute transition
jira.transition_issue("DEMO-123", transition_id="31", comment="Moving to in progress")
```

## JQL (JIRA Query Language) Patterns

Common search patterns:

```python
# My open issues
"assignee = currentUser() AND status != Done"

# Recent issues in project
"project = PROJ AND created >= -7d ORDER BY created DESC"

# High priority bugs
"project = PROJ AND issuetype = Bug AND priority = High"

# Issues updated today
"updated >= startOfDay()"

# Multiple projects
"project in (PROJ1, PROJ2) AND status = 'In Progress'"
```

## Confluence Integration

```python
class ConfluenceClient:
    """Simple Confluence REST API client using Personal Access Token."""

    def __init__(self):
        config = load_jira_config()
        self.base_url = config.get('confluenceUrl', config['baseUrl']).rstrip('/')
        self.pat = config['personalAccessToken']

        # Create Bearer Auth header
        self.headers = {
            'Authorization': f'Bearer {self.pat}',
            'Content-Type': 'application/json'
        }

    def get_page(self, page_id):
        """Get Confluence page by ID."""
        url = f"{self.base_url}/rest/api/content/{page_id}"
        params = {'expand': 'body.storage,version'}
        response = requests.get(url, headers=self.headers, params=params)
        response.raise_for_status()
        return response.json()

    def search_pages(self, cql):
        """Search pages using CQL."""
        url = f"{self.base_url}/rest/api/content/search"
        params = {'cql': cql}
        response = requests.get(url, headers=self.headers, params=params)
        response.raise_for_status()
        return response.json()
```

## Common Mistakes

| Mistake | Fix |
|---------|-----|
| Creating project-local .env files | Always use `~/.claude/settings.json` |
| Writing setup scripts for credentials | Guide user to edit settings.json directly |
| Hardcoding credentials in scripts | Always load from `~/.claude/settings.json` |
| Using Basic Auth with username:password | Use Bearer token with `Authorization: Bearer <token>` |
| Trying invalid status transitions | Always call `get_transitions()` first |
| Not URL-encoding JQL queries | Use `requests` params or `urllib.parse.quote()` |
| Assuming project keys | List projects first with `/rest/api/2/project` |
| Missing required fields in create | Check project configuration for required fields |

## Error Handling

```python
try:
    jira = JiraClient()
    issue = jira.get_issue("DEMO-123")
except FileNotFoundError as e:
    print(f"Configuration error: {e}")
    print("Please add JIRA credentials to ~/.claude/settings.json")
except ValueError as e:
    print(f"Configuration error: {e}")
except requests.exceptions.HTTPError as e:
    if e.response.status_code == 401:
        print("Authentication failed. Check credentials in settings.")
    elif e.response.status_code == 404:
        print("Issue not found. Check issue key.")
    else:
        print(f"JIRA API error: {e}")
```

## Security Notes

1. **Never log or print tokens** - they should only exist in settings.json
2. **Use Personal Access Tokens (PAT)** - prefer PAT over passwords for modern JIRA
3. **Restrict settings.json permissions** - `chmod 600 ~/.claude/settings.json`
4. **Don't commit settings** - add `settings.json` to `.gitignore`

## First-Time Setup Guide

When user hasn't configured credentials yet, provide these instructions:

```
To use JIRA integration, add your credentials to Claude Code settings:

1. Create/edit ~/.claude/settings.json:

{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-personal-access-token"
    }
  }
}

2. (Optional) For Confluence access, add:

{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "confluenceUrl": "https://confluence.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-personal-access-token"
    }
  }
}

3. Secure the file:
   chmod 600 ~/.claude/settings.json

4. Test connection:
   python3 -c "from jira_client import JiraClient; JiraClient().search_issues('order by created DESC', 1)"
```

## Authentication Method

JIRA integration uses **Personal Access Token (PAT)** authentication with the Bearer token scheme:

```python
headers = {
    'Authorization': 'Bearer <your-personal-access-token>',
    'Content-Type': 'application/json'
}
```

This replaces the legacy Basic Auth approach (username:password) and is the recommended authentication method for modern JIRA instances.

---

## Real-World Impact

**Before this skill:**
- Agents create throwaway scripts with hardcoded credentials
- No reusable patterns across sessions
- Security risks from credential exposure
- Inconsistent API usage

**With this skill:**
- Single source of truth for credentials
- Reusable client pattern across projects
- Secure credential management
- Consistent REST API patterns
