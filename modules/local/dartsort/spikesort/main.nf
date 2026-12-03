// Spike sorting with DARTsort (aind-ephys-spikesort-dartsort)
process DARTSORT_SPIKESORT {
    tag 'spikesort-dartsort'
    label 'process_gpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_dartsort.py..."
    spikesort_dartsort.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        ${motion_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --sorter.preprocessing '${params.dartsort_preprocessing}' \\
        --sorter.work_in_tmpdir '${params.dartsort_work_in_tmpdir}' \\
        --sorter.copy_recording_to_tmpdir '${params.dartsort_copy_recording_to_tmpdir}' \\
        --sorter.tmpdir_parent '${params.dartsort_tmpdir_parent}' \\
        --sorter.voltage_threshold '${params.dartsort_voltage_threshold}' \\

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
