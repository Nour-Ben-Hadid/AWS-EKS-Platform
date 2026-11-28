
from pathlib import Path
import re
import subprocess

VALUES_FILE = Path("helm/aws-eks-app/values.yaml")


def terraform_output(name):
    return subprocess.check_output(
        ["terraform", "-chdir=terraform", "output", "-raw", name],
        text=True,
    ).strip()


rds_endpoint = terraform_output("rds_endpoint")
rds_secret_arn = terraform_output("rds_secret_arn")

content = VALUES_FILE.read_text()


def replace_field(section, field, value):
    global content

    pattern = rf"(?m)^({section}:\n(?:[ \t]+[^\n]*\n)*?[ \t]+{field}:[ \t]*)[^\n]*"

    updated, count = re.subn(
        pattern,
        lambda match: match.group(1) + f'"{value}"',
        content,
        count=1,
    )

    if count != 1:
        raise RuntimeError(f"Could not update {section}.{field}")

    content = updated


# Insert or update the RDS endpoint without duplicates
if re.search(r"(?m)^  POSTGRES_SERVER:", content):
    replace_field("env", "POSTGRES_SERVER", rds_endpoint)
else:
    content, count = re.subn(
        r"(?m)^(env:\n)",
        lambda match: match.group(1)
        + f'  POSTGRES_SERVER: "{rds_endpoint}"\n',
        content,
        count=1,
    )
    if count != 1:
        raise RuntimeError("Could not find env section")

# Enable ESO and provide the current RDS secret ARN
replace_field("externalSecret", "enabled", "true")
replace_field("externalSecret", "rdsSecretArn", rds_secret_arn)

VALUES_FILE.write_text(content)

print("Helm RDS configuration updated successfully.")
