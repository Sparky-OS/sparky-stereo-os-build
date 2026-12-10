#!/bin/bash
# Row 681: the run's shared folders over 9p: the kit and the stage read only, the results read-write, the run's secrets
# (the person's login password, the servers' passwords) read only and readable by root alone in the guest.
modprobe 9pnet_virtio; modprobe 9p
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d "\000" <"$f" && echo; done; }
for _ in $(seq 1 300); do t=$(tags); echo "$t" | grep -qx results && echo "$t" | grep -qx secrets && break; sleep 0.1; done
t=$(tags)
mount -t 9p -o trans=virtio,version=9p2000.L,rw results /results
mount -t 9p -o trans=virtio,version=9p2000.L,ro,access=0 secrets /secrets
! echo "$t" | grep -qx kit || mount -t 9p -o trans=virtio,version=9p2000.L,ro kit /kit
! echo "$t" | grep -qx stage || mount -t 9p -o trans=virtio,version=9p2000.L,ro stage /stage
