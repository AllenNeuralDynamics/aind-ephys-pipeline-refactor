// Provenance: record the pipeline version, run settings and effective parameters
process EPHYS_PROVENANCE {
    tag "${meta.id}"
    label 'process_single'

    input:
    tuple val(meta), val(provenance_json)

    output:
    tuple val(meta), path('provenance.json'), emit: provenance


    script:
    """
    #!/usr/bin/env bash
    set -e

    cat > provenance.json <<'PROVENANCE_EOF'
${groovy.json.JsonOutput.prettyPrint(provenance_json)}
PROVENANCE_EOF
    """

    stub:
    """
    cat > provenance.json <<'PROVENANCE_EOF'
${groovy.json.JsonOutput.prettyPrint(provenance_json)}
PROVENANCE_EOF
    """
}
