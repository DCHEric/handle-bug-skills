#!/usr/bin/env python3
"""
Generate pre-signed download URL for Baidu BOS using STS credentials
"""
import sys
import json

from baidubce.auth.bce_credentials import BceCredentials
from baidubce.bce_client_configuration import BceClientConfiguration
from baidubce.services.bos.bos_client import BosClient


def generate_download_url(sts_info):
    required_fields = ['accessKeyId', 'accessKeySecret', 'securityToken',
                      'endpoint', 'bucketName', 'fileKey']
    missing_fields = [field for field in required_fields if field not in sts_info]
    if missing_fields:
        raise KeyError(f"Missing required fields: {', '.join(missing_fields)}")

    config = BceClientConfiguration(
        credentials=BceCredentials(
            sts_info['accessKeyId'],
            sts_info['accessKeySecret']
        ),
        endpoint=sts_info['endpoint'],
        security_token=sts_info['securityToken']
    )

    bos_client = BosClient(config)
    download_url = bos_client.generate_pre_signed_url(
        bucket_name=sts_info['bucketName'],
        key=sts_info['fileKey'],
        expiration_in_seconds=-1
    )

    return download_url


def main():
    if len(sys.argv) != 2:
        print("Usage: python generate_url.py '<sts_info_json>'", file=sys.stderr)
        sys.exit(1)

    try:
        sts_info = json.loads(sys.argv[1])
        url = generate_download_url(sts_info)
        if isinstance(url, bytes):
            url = url.decode('utf-8')
        print(url)
    except json.JSONDecodeError as e:
        print(f"Error: Invalid JSON input - {e}", file=sys.stderr)
        sys.exit(1)
    except KeyError as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(f"Error: Failed to generate download URL - {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == '__main__':
    main()
