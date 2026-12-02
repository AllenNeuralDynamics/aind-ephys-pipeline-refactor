// Plots and Figpack visualizations (aind-ephys-visualization)
process EPHYS_VISUALIZATION {
    tag 'visualization'
    label 'process_cpu'

    input:
    tuple val(meta), path(job), path(preprocessed), path(viz), path(motion), val(postprocessed), path(unit_labels), path(sorting_data_process)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('visualization_*.json', arity: '0..*'), emit: visualization
    tuple val(meta), path('data_process_visualization_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def job_arg = job ? "--job ${[job].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    // the analyzer's location (read in place, not staged)
    def postprocessed_arg = postprocessed ? "--postprocessed '${postprocessed}'" : ''
    def unit_labels_arg = unit_labels ? "--unit-labels ${[unit_labels].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def sorting_data_process_arg = sorting_data_process ? "--data-process-spikesorting ${[sorting_data_process].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running visualization.py..."
    visualization.py \\
        --session ecephys_session \\
        ${job_arg} \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --preprocessedviz ${[viz].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${motion_arg} \\
        ${postprocessed_arg} \\
        ${unit_labels_arg} \\
        ${sorting_data_process_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.visualization.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.visualization.job_kwargs.progress_bar}' \\
        --timeseries.n_snippets_per_segment '${params.visualization.timeseries.n_snippets_per_segment}' \\
        --timeseries.snippet_duration_s '${params.visualization.timeseries.snippet_duration_s}' \\
        --drift.detection.peak_sign '${params.visualization.drift.detection.peak_sign}' \\
        --drift.detection.detect_threshold '${params.visualization.drift.detection.detect_threshold}' \\
        --drift.detection.exclude_sweep_ms '${params.visualization.drift.detection.exclude_sweep_ms}' \\
        --drift.localization.ms_before '${params.visualization.drift.localization.ms_before}' \\
        --drift.localization.ms_after '${params.visualization.drift.localization.ms_after}' \\
        --drift.localization.radius_um '${params.visualization.drift.localization.radius_um}' \\
        --drift.n_skip '${params.visualization.drift.n_skip}' \\
        --drift.alpha '${params.visualization.drift.alpha}' \\
        --drift.vmin '${params.visualization.drift.vmin}' \\
        --drift.vmax '${params.visualization.drift.vmax}' \\
        --drift.cmap '${params.visualization.drift.cmap}' \\
        --drift.figsize ${params.visualization.drift.figsize?.join(' ') ?: 'null'} \\
        --motion.cmap '${params.visualization.motion.cmap}' \\
        --motion.scatter_decimate '${params.visualization.motion.scatter_decimate}' \\
        --motion.figsize ${params.visualization.motion.figsize?.join(' ') ?: 'null'}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch "visualization_${meta.id}.json" "data_process_visualization_${meta.id}.json"
    """
}
