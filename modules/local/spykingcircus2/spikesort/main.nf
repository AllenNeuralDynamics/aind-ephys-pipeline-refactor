// Spike sorting with SpyKING CIRCUS 2 (aind-ephys-spikesort-spykingcircus2)
process SPYKINGCIRCUS2_SPIKESORT {
    tag 'spikesort-spykingcircus2'
    label 'process_cpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_spykingcircus2.py..."
    spikesort_spykingcircus2.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.spikesorting.spykingcircus2.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.spikesorting.spykingcircus2.job_kwargs.progress_bar}' \\
        --sorter.general.ms_before '${params.spikesorting.spykingcircus2.sorter.general.ms_before}' \\
        --sorter.general.ms_after '${params.spikesorting.spykingcircus2.sorter.general.ms_after}' \\
        --sorter.general.radius_um '${params.spikesorting.spykingcircus2.sorter.general.radius_um}' \\
        --sorter.filtering.freq_min '${params.spikesorting.spykingcircus2.sorter.filtering.freq_min}' \\
        --sorter.filtering.freq_max '${params.spikesorting.spykingcircus2.sorter.filtering.freq_max}' \\
        --sorter.filtering.ftype '${params.spikesorting.spykingcircus2.sorter.filtering.ftype}' \\
        --sorter.filtering.filter_order '${params.spikesorting.spykingcircus2.sorter.filtering.filter_order}' \\
        --sorter.whitening.mode '${params.spikesorting.spykingcircus2.sorter.whitening.mode}' \\
        --sorter.whitening.regularize '${params.spikesorting.spykingcircus2.sorter.whitening.regularize}' \\
        --sorter.detection.method '${params.spikesorting.spykingcircus2.sorter.detection.method}' \\
        --sorter.detection.method_kwargs.peak_sign '${params.spikesorting.spykingcircus2.sorter.detection.method_kwargs.peak_sign}' \\
        --sorter.detection.method_kwargs.detect_threshold '${params.spikesorting.spykingcircus2.sorter.detection.method_kwargs.detect_threshold}' \\
        --sorter.selection.method '${params.spikesorting.spykingcircus2.sorter.selection.method}' \\
        --sorter.selection.method_kwargs.n_peaks_per_channel '${params.spikesorting.spykingcircus2.sorter.selection.method_kwargs.n_peaks_per_channel}' \\
        --sorter.selection.method_kwargs.min_n_peaks '${params.spikesorting.spykingcircus2.sorter.selection.method_kwargs.min_n_peaks}' \\
        --sorter.selection.method_kwargs.select_per_channel '${params.spikesorting.spykingcircus2.sorter.selection.method_kwargs.select_per_channel}' \\
        --sorter.apply_motion_correction '${params.spikesorting.spykingcircus2.sorter.apply_motion_correction}' \\
        --sorter.motion_correction.preset '${params.spikesorting.spykingcircus2.sorter.motion_correction.preset}' \\
        --sorter.merging.max_distance_um '${params.spikesorting.spykingcircus2.sorter.merging.max_distance_um}' \\
        --sorter.clustering.method '${params.spikesorting.spykingcircus2.sorter.clustering.method}' \\
        --sorter.cleaning.min_snr '${params.spikesorting.spykingcircus2.sorter.cleaning.min_snr}' \\
        --sorter.cleaning.max_jitter_ms '${params.spikesorting.spykingcircus2.sorter.cleaning.max_jitter_ms}' \\
        --sorter.cleaning.sparsify_threshold '${params.spikesorting.spykingcircus2.sorter.cleaning.sparsify_threshold}' \\
        --sorter.cleaning.mean_sd_ratio_threshold '${params.spikesorting.spykingcircus2.sorter.cleaning.mean_sd_ratio_threshold}' \\
        --sorter.min_firing_rate '${params.spikesorting.spykingcircus2.sorter.min_firing_rate}' \\
        --sorter.matching.method '${params.spikesorting.spykingcircus2.sorter.matching.method}' \\
        --sorter.apply_preprocessing '${params.spikesorting.spykingcircus2.sorter.apply_preprocessing}' \\
        --sorter.apply_whitening '${params.spikesorting.spykingcircus2.sorter.apply_whitening}' \\
        --sorter.cache_preprocessing.mode '${params.spikesorting.spykingcircus2.sorter.cache_preprocessing.mode}' \\
        --sorter.chunk_preprocessing.memory_limit '${params.spikesorting.spykingcircus2.sorter.chunk_preprocessing.memory_limit}' \\
        --sorter.multi_units_only '${params.spikesorting.spykingcircus2.sorter.multi_units_only}' \\
        --sorter.seed '${params.spikesorting.spykingcircus2.sorter.seed}' \\
        --sorter.deterministic_peaks_detection '${params.spikesorting.spykingcircus2.sorter.deterministic_peaks_detection}' \\
        --sorter.debug '${params.spikesorting.spykingcircus2.sorter.debug}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
