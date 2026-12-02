// Quality control per job (aind-ephys-processing-qc)
process EPHYS_QUALITYCONTROL {
    tag 'quality-control'
    label 'process_cpu'

    input:
    // this job's own outputs (one recording), joined by meta
    tuple val(meta), path(job), path(preprocessed), path(motion), val(postprocessed), path(spikesorted_motion),
          path(curation), path(unit_labels), path(visualization), path(data_process)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    path 'quality_control_*.json', emit: json
    path 'quality_control_*', type: 'dir', emit: figures

    script:
    def preprocessed_arg = preprocessed ? "--preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    // the analyzer's location (read in place, not staged)
    def postprocessed_arg = postprocessed ? "--postprocessed '${postprocessed}'" : ''
    def spikesorted_motion_arg = spikesorted_motion ? "--spikesorted-motion ${[spikesorted_motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def curation_arg = curation ? "--curation ${[curation].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def unit_labels_arg = unit_labels ? "--unit-labels ${[unit_labels].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def visualization_arg = visualization ? "--visualization ${[visualization].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def data_process_arg = data_process ? "--data-process ${[data_process].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running quality_control.py..."
    quality_control.py \\
        --session ecephys_session \\
        --job ${[job].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${preprocessed_arg} \\
        ${motion_arg} \\
        ${postprocessed_arg} \\
        ${spikesorted_motion_arg} \\
        ${curation_arg} \\
        ${unit_labels_arg} \\
        ${visualization_arg} \\
        ${data_process_arg} \\
        --n-jobs ${task.cpus}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "quality_control_${meta.id}"
    touch "quality_control_${meta.id}.json"
    """
}
