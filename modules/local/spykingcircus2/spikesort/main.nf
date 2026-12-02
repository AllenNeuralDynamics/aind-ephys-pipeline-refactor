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
        --sorter.general.ms_before '${params.spykingcircus2_general_ms_before}' \\
        --sorter.general.ms_after '${params.spykingcircus2_general_ms_after}' \\
        --sorter.general.radius_um '${params.spykingcircus2_general_radius_um}' \\
        --sorter.filtering.freq_min '${params.spykingcircus2_filtering_freq_min}' \\
        --sorter.filtering.freq_max '${params.spykingcircus2_filtering_freq_max}' \\
        --sorter.filtering.ftype '${params.spykingcircus2_filtering_ftype}' \\
        --sorter.filtering.filter_order '${params.spykingcircus2_filtering_filter_order}' \\
        --sorter.whitening.mode '${params.spykingcircus2_whitening_mode}' \\
        --sorter.whitening.regularize '${params.spykingcircus2_whitening_regularize}' \\
        --sorter.detection.method '${params.spykingcircus2_detection_method}' \\
        --sorter.detection.method_kwargs.peak_sign '${params.spykingcircus2_detection_method_kwargs_peak_sign}' \\
        --sorter.detection.method_kwargs.detect_threshold '${params.spykingcircus2_detection_method_kwargs_detect_threshold}' \\
        --sorter.selection.method '${params.spykingcircus2_selection_method}' \\
        --sorter.selection.method_kwargs.n_peaks_per_channel '${params.spykingcircus2_selection_method_kwargs_n_peaks_per_channel}' \\
        --sorter.selection.method_kwargs.min_n_peaks '${params.spykingcircus2_selection_method_kwargs_min_n_peaks}' \\
        --sorter.selection.method_kwargs.select_per_channel '${params.spykingcircus2_selection_method_kwargs_select_per_channel}' \\
        --sorter.apply_motion_correction '${params.spykingcircus2_apply_motion_correction}' \\
        --sorter.motion_correction.preset '${params.spykingcircus2_motion_correction_preset}' \\
        --sorter.merging.max_distance_um '${params.spykingcircus2_merging_max_distance_um}' \\
        --sorter.clustering.method '${params.spykingcircus2_clustering_method}' \\
        --sorter.cleaning.min_snr '${params.spykingcircus2_cleaning_min_snr}' \\
        --sorter.cleaning.max_jitter_ms '${params.spykingcircus2_cleaning_max_jitter_ms}' \\
        --sorter.cleaning.sparsify_threshold '${params.spykingcircus2_cleaning_sparsify_threshold}' \\
        --sorter.cleaning.mean_sd_ratio_threshold '${params.spykingcircus2_cleaning_mean_sd_ratio_threshold}' \\
        --sorter.min_firing_rate '${params.spykingcircus2_min_firing_rate}' \\
        --sorter.matching.method '${params.spykingcircus2_matching_method}' \\
        --sorter.apply_preprocessing '${params.spykingcircus2_apply_preprocessing}' \\
        --sorter.apply_whitening '${params.spykingcircus2_apply_whitening}' \\
        --sorter.cache_preprocessing.mode '${params.spykingcircus2_cache_preprocessing_mode}' \\
        --sorter.chunk_preprocessing.memory_limit '${params.spykingcircus2_chunk_preprocessing_memory_limit}' \\
        --sorter.multi_units_only '${params.spykingcircus2_multi_units_only}' \\
        --sorter.seed '${params.spykingcircus2_seed}' \\
        --sorter.deterministic_peaks_detection '${params.spykingcircus2_deterministic_peaks_detection}' \\
        --sorter.debug '${params.spykingcircus2_debug}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
