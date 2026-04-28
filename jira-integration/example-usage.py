#!/usr/bin/env python3
"""
JIRA Integration Example Usage

This script demonstrates how to use the JIRA integration skill
with Claude Code settings for secure credential management.

Authentication: Uses Personal Access Token (PAT) with Bearer token scheme.

Prerequisites:
- Configure ~/.claude/settings.json with JIRA credentials
- Install requests: pip install requests

Usage:
    python example-usage.py
"""

import json
import os
import requests
from typing import Dict, List, Optional


def load_jira_config() -> Dict[str, str]:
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
            '      "username": "your-username",\n'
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

    def search_issues(self, jql: str, max_results: int = 50) -> Dict:
        """Search issues using JQL."""
        url = f"{self.base_url}/rest/api/2/search"
        params = {'jql': jql, 'maxResults': max_results}
        response = requests.get(url, headers=self.headers, params=params)
        response.raise_for_status()
        return response.json()

    def get_issue(self, issue_key: str) -> Dict:
        """Get issue details by key."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()

    def create_issue(self, project_key: str, summary: str,
                     description: str, issue_type: str = "Task") -> Dict:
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

    def get_transitions(self, issue_key: str) -> Dict:
        """Get available transitions for an issue."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}/transitions"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()

    def transition_issue(self, issue_key: str, transition_id: str,
                        comment: Optional[str] = None) -> bool:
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

    def add_comment(self, issue_key: str, comment: str) -> Dict:
        """Add comment to an issue."""
        url = f"{self.base_url}/rest/api/2/issue/{issue_key}/comment"
        data = {"body": comment}
        response = requests.post(url, headers=self.headers, json=data)
        response.raise_for_status()
        return response.json()

    def list_projects(self) -> List[Dict]:
        """List all accessible projects."""
        url = f"{self.base_url}/rest/api/2/project"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()

    def get_project(self, project_key: str) -> Dict:
        """Get project details."""
        url = f"{self.base_url}/rest/api/2/project/{project_key}"
        response = requests.get(url, headers=self.headers)
        response.raise_for_status()
        return response.json()


def example_search_issues(client: JiraClient):
    """Example: Search for issues using JQL."""
    print("\n=== Example 1: Search Issues ===")

    # Search for open issues in a project
    jql = "project = OTA AND status = Open ORDER BY created DESC"
    results = client.search_issues(jql, max_results=5)

    print(f"Found {results['total']} issues")
    print("\nFirst 5 issues:")
    for issue in results['issues']:
        key = issue['key']
        summary = issue['fields']['summary']
        status = issue['fields']['status']['name']
        print(f"  {key}: {summary} [{status}]")


def example_get_issue_details(client: JiraClient, issue_key: str):
    """Example: Get detailed information about an issue."""
    print(f"\n=== Example 2: Get Issue Details ({issue_key}) ===")

    try:
        issue = client.get_issue(issue_key)
        fields = issue['fields']

        print(f"Key: {issue['key']}")
        print(f"Type: {fields['issuetype']['name']}")
        print(f"Status: {fields['status']['name']}")
        print(f"Priority: {fields['priority']['name']}")
        print(f"Summary: {fields['summary']}")
        print(f"Description: {fields['description'][:100]}...")

        if fields.get('assignee'):
            print(f"Assignee: {fields['assignee']['displayName']}")
        else:
            print("Assignee: Unassigned")

    except requests.exceptions.HTTPError as e:
        if e.response.status_code == 404:
            print(f"Issue {issue_key} not found")
        else:
            raise


def example_create_issue(client: JiraClient, project_key: str):
    """Example: Create a new issue."""
    print(f"\n=== Example 3: Create Issue in {project_key} ===")

    try:
        new_issue = client.create_issue(
            project_key=project_key,
            summary="Example issue created via API",
            description="This is a test issue created using the JIRA integration skill",
            issue_type="Task"
        )

        issue_key = new_issue['key']
        print(f"✓ Created issue: {issue_key}")
        print(f"  URL: {client.base_url}/browse/{issue_key}")
        return issue_key

    except requests.exceptions.HTTPError as e:
        print(f"✗ Failed to create issue: {e}")
        return None


def example_update_status(client: JiraClient, issue_key: str):
    """Example: Update issue status."""
    print(f"\n=== Example 4: Update Status ({issue_key}) ===")

    try:
        # First, get available transitions
        transitions = client.get_transitions(issue_key)

        print("Available transitions:")
        for t in transitions['transitions']:
            print(f"  {t['id']}: {t['name']}")

        if transitions['transitions']:
            # Take the first available transition as example
            transition_id = transitions['transitions'][0]['id']
            transition_name = transitions['transitions'][0]['name']

            confirm = input(f"\nExecute transition to '{transition_name}'? (y/n): ")
            if confirm.lower() == 'y':
                client.transition_issue(
                    issue_key,
                    transition_id,
                    comment="Status updated via JIRA integration skill example"
                )
                print(f"✓ Transitioned to: {transition_name}")
        else:
            print("No transitions available for this issue")

    except requests.exceptions.HTTPError as e:
        print(f"✗ Failed to update status: {e}")


def example_list_projects(client: JiraClient):
    """Example: List all accessible projects."""
    print("\n=== Example 5: List Projects ===")

    projects = client.list_projects()
    print(f"Found {len(projects)} projects:")

    for project in projects[:10]:  # Show first 10
        print(f"  {project['key']}: {project['name']}")

    if len(projects) > 10:
        print(f"  ... and {len(projects) - 10} more")

    return [p['key'] for p in projects]


def example_jql_patterns(client: JiraClient):
    """Example: Common JQL query patterns."""
    print("\n=== Example 6: JQL Query Patterns ===")

    patterns = [
        ("My open issues", "assignee = currentUser() AND status != Done"),
        ("High priority bugs", "issuetype = Bug AND priority = High"),
        ("Recent issues", "created >= -7d ORDER BY created DESC"),
        ("In progress", "status = 'In Progress'"),
    ]

    for name, jql in patterns:
        try:
            results = client.search_issues(jql, max_results=1)
            count = results['total']
            print(f"  {name}: {count} issues")
            print(f"    JQL: {jql}")
        except Exception as e:
            print(f"  {name}: Query failed - {e}")


def main():
    """Run all examples."""
    print("=" * 60)
    print("JIRA Integration Skill - Example Usage")
    print("=" * 60)

    try:
        # Initialize client (loads from ~/.claude/settings.json)
        print("\nInitializing JIRA client...")
        client = JiraClient()
        print("✓ Connected to JIRA")

        # Example 1: Search issues
        example_search_issues(client)

        # Example 5: List projects (run early to get project keys)
        project_keys = example_list_projects(client)

        # Example 6: JQL patterns
        example_jql_patterns(client)

        # Interactive examples (require user input)
        if project_keys:
            print("\n" + "=" * 60)
            print("Interactive Examples")
            print("=" * 60)

            # Ask for project key
            print(f"\nAvailable projects: {', '.join(project_keys[:5])}")
            project_key = input("Enter project key for examples (or press Enter to skip): ").strip()

            if project_key:
                # Example 3: Create issue
                new_issue_key = example_create_issue(client, project_key)

                # Example 2: Get issue details
                if new_issue_key:
                    example_get_issue_details(client, new_issue_key)

                    # Example 4: Update status
                    example_update_status(client, new_issue_key)

        print("\n" + "=" * 60)
        print("Examples completed successfully!")
        print("=" * 60)

    except FileNotFoundError as e:
        print(f"\n✗ Configuration Error:\n{e}")

    except ValueError as e:
        print(f"\n✗ Configuration Error: {e}")

    except requests.exceptions.HTTPError as e:
        if e.response.status_code == 401:
            print("\n✗ Authentication failed. Check credentials in ~/.claude/settings.json")
        else:
            print(f"\n✗ JIRA API Error: {e}")

    except requests.exceptions.ConnectionError:
        print("\n✗ Connection failed. Check JIRA URL and network connection")

    except Exception as e:
        print(f"\n✗ Unexpected error: {e}")


if __name__ == "__main__":
    main()
