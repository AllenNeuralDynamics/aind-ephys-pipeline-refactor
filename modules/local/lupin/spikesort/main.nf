// Spike sorting with Lupin (aind-ephys-spikesort-lupin)
process LUPIN_SPIKESORT {
    tag 'spikesort-lupin'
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

    echo "[${task.tag}] running spikesort_lupin.py..."
    spikesort_lupin.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --sorter.apply_preprocessing '${params.lupin_apply_preprocessing}' \\
        --sorter.apply_motion_correction '${params.lupin_apply_motion_correction}' \\
        --sorter.motion_correction_preset '${params.lupin_motion_correction_preset}' \\
        --sorter.clustering_ms_before '${params.lupin_clustering_ms_before}' \\
        --sorter.clustering_ms_after '${params.lupin_clustering_ms_after}' \\
        --sorter.whitening_radius_um '${params.lupin_whitening_radius_um}' \\
        --sorter.detection_radius_um '${params.lupin_detection_radius_um}' \\
        --sorter.features_radius_um '${params.lupin_features_radius_um}' \\
        --sorter.split_radius_um '${params.lupin_split_radius_um}' \\
        --sorter.template_radius_um '${params.lupin_template_radius_um}' \\
        --sorter.freq_min '${params.lupin_freq_min}' \\
        --sorter.freq_max '${params.lupin_freq_max}' \\
        --sorter.cache_preprocessing_mode '${params.lupin_cache_preprocessing_mode}' \\
        --sorter.peak_sign '${params.lupin_peak_sign}' \\
        --sorter.detect_threshold '${params.lupin_detect_threshold}' \\
        --sorter.n_peaks_per_channel '${params.lupin_n_peaks_per_channel}' \\
        --sorter.n_svd_components_per_channel '${params.lupin_n_svd_components_per_channel}' \\
        --sorter.n_pca_features '${params.lupin_n_pca_features}' \\
        --sorter.clustering_recursive_depth '${params.lupin_clustering_recursive_depth}' \\
        --sorter.ms_before '${params.lupin_ms_before}' \\
        --sorter.ms_after '${params.lupin_ms_after}' \\
        --sorter.template_sparsify_threshold '${params.lupin_template_sparsify_threshold}' \\
        --sorter.template_min_snr_ptp '${params.lupin_template_min_snr_ptp}' \\
        --sorter.template_max_jitter_ms '${params.lupin_template_max_jitter_ms}' \\
        --sorter.template_matching_engine '${params.lupin_template_matching_engine}' \\
        --sorter.min_firing_rate '${params.lupin_min_firing_rate}' \\
        --sorter.gather_mode '${params.lupin_gather_mode}' \\
        --sorter.seed '${params.lupin_seed}' \\
        --sorter.save_array '${params.lupin_save_array}' \\
        --sorter.debug '${params.lupin_debug}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
