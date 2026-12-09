#!/usr/bin/env bash
# Delete the cluster and free its memory.
export PATH="$HOME/bin:$PATH"
kind delete cluster --name shop
