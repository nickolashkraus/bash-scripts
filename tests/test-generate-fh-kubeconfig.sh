#!/usr/bin/env bash
set -euo pipefail
mkdir -p real/ links/
ln -s ../real/kubeconfig links/second
ln -s second links/output
cat >bin/gcloud <<'STUB'
#!/usr/bin/env bash
if [[ "$4" == *sandbox && -e invalid ]]; then
  cat invalid
else
  echo '{"endpoint":"127.0.0.1","masterAuth":{"clusterCaCertificate":"Y2VydA=="}}'
fi
STUB
chmod +x bin/gcloud
"${BASH}" "${REPO}/generate-fh-kubeconfig" -o links/output
[[ $(grep -c 'server: "https://127.0.0.1"' real/kubeconfig) == 4 ]] || exit 1
[[ $(grep -c 'certificate-authority-data: "Y2VydA=="' real/kubeconfig) == 4 ]] || exit 1
[[ -L links/output && -L links/second ]] || exit 1
cp real/kubeconfig previous
for response in '{}' 'not JSON' '{"endpoint":"x"}' '{"endpoint":"","masterAuth":{"clusterCaCertificate":"Y2VydA=="}}'; do
  echo "${response}" >invalid
  if "${BASH}" "${REPO}/generate-fh-kubeconfig" -o links/output; then exit 1; fi
  cmp previous real/kubeconfig
  [[ -L links/output && -L links/second ]] || exit 1
done

# A client that cannot parse the completed config leaves the old target intact.
rm invalid
cat >bin/kubectl <<'STUB'
#!/usr/bin/env bash
[[ $1 == config && $2 == view && $3 == --kubeconfig && -s $4 ]] || exit 2
touch validated
exit 1
STUB
chmod +x bin/kubectl
if "${BASH}" "${REPO}/generate-fh-kubeconfig" -o links/output; then exit 1; fi
[[ -e validated && -L links/output && -L links/second ]] || exit 1
cmp previous real/kubeconfig
