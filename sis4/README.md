# SIS 4 — Working with Ansible

One playbook automates everything from SIS 1–3 on both VMs, with smoke tests.

| File | What |
|---|---|
| [`playbook.yml`](playbook.yml) | time sync and base packages on all VMs; backend: Git PPA, pip, users and groups, folders and permissions, limited sudo, systemd unit, UFW; frontend: Nginx, site folder, UFW; 16 smoke tests |
| [`inventory.ini`](inventory.ini) | the two VMs: frontend runs Ansible locally (control node), backend over SSH |
| `SIS4_report.docx` | report |

Run on the frontend VM:

```bash
ansible-playbook -i inventory.ini playbook.yml
```

`PLAY RECAP` with `failed=0` means every smoke test passed.

Next steps: SIS 5 (OpenTofu creates the VMs and runs this setup) — [`../sis5`](../sis5),
and the final project with Ansible roles — [`../final`](../final).
