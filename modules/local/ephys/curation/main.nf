// QC thresholds and UnitRefine/Bombcell unit classification (aind-ephys-curation)
process EPHYS_CURATION {
    tag 'curation'
    label 'process_cpu'

    input:
    tuple val(meta), path(postprocessed)
    path params_file

    output:
    tuple val(meta), path('unit_labels_*.csv', arity: '0..*'), emit: unit_labels
    tuple val(meta), path('curation_*.json', arity: '0..*'), emit: curation
    tuple val(meta), path('unit_merges_*.json', arity: '0..*'), emit: merges
    tuple val(meta), path('{qc_*.npy,unit_classifier_*.csv}', arity: '0..*'), emit: mock
    tuple val(meta), path('data_process_curation_*.json', arity: '0..*'), emit: data_process

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running curation.py..."
    curation.py \\
        --postprocessed ${postprocessed} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --params ${params_file}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch unit_labels_${meta.id}.csv curation_${meta.id}.json unit_merges_${meta.id}.json data_process_curation_${meta.id}.json
    """
}
