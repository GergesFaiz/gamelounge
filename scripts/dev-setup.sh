#!/usr/bin/env bash
# Installs the .NET 10 SDK and makes sure a local PostgreSQL 16 server is running.
# Ubuntu 24.04. Run as root (or with sudo). Idempotent.
set -euo pipefail

if ! command -v dotnet >/dev/null 2>&1 || ! dotnet --list-sdks | grep -q '^10\.'; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq dotnet-sdk-10.0
fi

if ! command -v pg_ctlcluster >/dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq postgresql
fi

if ! pg_lsclusters -h | grep -q online; then
  ver=$(pg_lsclusters -h | awk 'NR==1{print $1}')
  name=$(pg_lsclusters -h | awk 'NR==1{print $2}')
  pg_ctlcluster "$ver" "$name" start
fi

su postgres -c "psql -q -c \"ALTER USER postgres PASSWORD 'postgres';\""

dotnet --list-sdks
echo 'export GL_TEST_PG="Host=localhost;Username=postgres;Password=postgres"'
