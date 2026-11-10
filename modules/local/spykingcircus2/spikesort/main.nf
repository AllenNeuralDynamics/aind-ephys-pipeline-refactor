// Spike sorting with SpyKING CIRCUS 2 (aind-ephys-spikesort-spykingcircus2)
process SPYKINGCIRCUS2_SPIKESORT {
    tag 'spikesort-spykingcircus2'
    label 'process_cpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)
    path params_file

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_spykingcircus2.py..."
    spikesort_spykingcircus2.py \\
        --preprocessed ${preprocessed} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --params ${params_file}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir spikesorted_${meta.id}
    touch data_process_spikesorting_${meta.id}.json
    """
}
