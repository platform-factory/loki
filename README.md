# Loki

[Loki](https://grafana.com/oss/loki/) stores the logs of every environment and answers searches in them. It runs in the platform's shared environments as an ordinary service: its own repository, image, releases and permissions.

```text
the log collector ──> Loki ──> a bucket (30 days)
                       │
Grafana <──────────────┘
```

- **Every request names an environment.** Loki keeps each environment's logs apart and answers `401` without a name.
- **Only three programs can reach it:** Grafana, this cluster's log collector, and in shared-prod the receiver, which takes in the other environments' logs. The platform's network rules refuse everything else.
- **The bucket holds the logs.** The disk holds only what is not uploaded yet, and an index to work with.

## What is in this repository

| Path | What it is |
| --- | --- |
| [Dockerfile](Dockerfile) | The official image, at one exact version, with our settings added |
| [config/](config/) | Loki's settings, the same for every environment |
| [k8s/](k8s/) | What each environment runs. One folder for each environment. |
| [resources/](resources/) | The disk and bucket it asks the platform for. The platform makes them only because its own [allowances](https://github.com/platform-factory/platform-config/tree/main/fleet#disks-and-buckets) say Loki may have them. |
| [tests/](tests/) | `bash tests/check.sh` runs everything. It needs Docker, Helm and curl. |

Loki's file in [platform-apps](https://github.com/platform-factory/platform-apps/blob/main/observe/loki.yaml) registers it, like any other service.

## Release

A merge to `main` builds the image, scans it, tests it and uploads it. The run's summary shows its tag, such as `a1b2c3d4e5f6-20260101T090000Z`. Nothing runs it yet.

| Environment | How a release happens |
| --- | --- |
| [shared-nonprod](k8s/sharednp/loki/) | Put the tag in `k8s/sharednp/loki/values.yaml` by pull request. |
| [shared-prod](k8s/sharedprd/loki/) | Once shared-nonprod runs well, copy its `tag:` line to `k8s/sharedprd/loki/values.yaml` by pull request. |

To roll back, put the earlier tag back. Loki runs as one copy, because its disk can only be used by one, so it is away for a short time during each release. The collector keeps trying for about five minutes, so nothing is lost if the new copy is ready by then.

The scan stops a release for a serious finding. The ones we accept for now are in [platform-workflows](https://github.com/platform-factory/platform-workflows/blob/main/scan-exceptions/loki.json), each with a reason. An entry for something not fixed yet ends within 30 days, so a release after that needs the list to be looked at again.

## What a crash can lose

A normal stop loses nothing: Loki uploads everything first. That is a setting of ours (`flush_on_shutdown`). Without it, a restart lost lines in our tests, because Loki numbers a program's lines anew after an upload and then took new lines on its disk for ones it already had.

A crash cannot upload first. Loki reads the disk again when it starts, which brings back almost everything. It can lose a few lines of a program that had gone quiet, had its lines uploaded, and then wrote again just before the crash. For the same reason, do not call Loki's `/flush` by hand.

## Upgrade Loki

1. Read the [release notes](https://github.com/grafana/loki/releases).
2. In the [Dockerfile](Dockerfile), change the version and its sha256 together: `docker buildx imagetools inspect docker.io/grafana/loki:VERSION`. Change the version in [workload.yaml](workload.yaml) too.
3. Open a pull request. After the merge, release the new image as described above.
