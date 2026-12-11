# Devbox device project {{ context.project }}

Devboxes on your own devices: a laptop, a workstation or a small server running a single-node k3s cluster. This
setup creates:

- `bootstrap/apps/devbox-device/{{ context.project }}/project.yaml`: project `{{ context.project }}`, with agent
  workloads allowed, which devbox runners are.
- `bootstrap/apps/devbox-device/{{ context.project }}/substrate.yaml`: global service
  `devbox-substrate-{{ context.project }}`, which deploys Agent Substrate to every device in the project.
- `bootstrap/apps/devbox-device/{{ context.project }}/runner.yaml`: global service
  `devbox-runner-{{ context.project }}`, which deploys each device's default devbox runner.
- `helm/devbox-device/{{ context.project }}/`: their Helm values.

## Adding a device

Once this is merged and the controller has created the project, run on each device:

```sh
plural devbox up --project {{ context.project }}
```

It checks the device, registers its cluster in the project, installs the deployment operator and waits for the
runner. Console deploys Agent Substrate, then the runner.

## Day 2

- Chart versions, the default agent, the devbox image, SCM connections (Console's default one unless
  `scmConnections` lists others in `runner.yaml`) and Substrate's values: change the files here and merge a PR. Every device picks the
  change up.
- A device's runner sizes depend on its hardware. `plural devbox up` plans them from the node and stores them in the
  cluster's metadata (`devbox.runner`), which `runner-device.yaml.liquid` reads. Re-run `plural devbox up` with sizing flags to change them.
- Extra runners on a device: `plural devbox runner add`.
- Removing a device: `plural devbox down`. The project and global services stay for the other devices. Delete these
  files to remove the project's setup.
