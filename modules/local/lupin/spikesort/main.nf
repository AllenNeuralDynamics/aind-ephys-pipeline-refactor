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
        --job_kwargs.chunk_duration '${params.spikesorting.lupin.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.spikesorting.lupin.job_kwargs.progress_bar}' \\
        --sorter.apply_preprocessing '${params.spikesorting.lupin.sorter.apply_preprocessing}' \\
        --sorter.apply_motion_correction '${params.spikesorting.lupin.sorter.apply_motion_correction}' \\
        --sorter.motion_correction_preset '${params.spikesorting.lupin.sorter.motion_correction_preset}' \\
        --sorter.clustering_ms_before '${params.spikesorting.lupin.sorter.clustering_ms_before}' \\
        --sorter.clustering_ms_after '${params.spikesorting.lupin.sorter.clustering_ms_after}' \\
        --sorter.whitening_radius_um '${params.spikesorting.lupin.sorter.whitening_radius_um}' \\
        --sorter.detection_radius_um '${params.spikesorting.lupin.sorter.detection_radius_um}' \\
        --sorter.features_radius_um '${params.spikesorting.lupin.sorter.features_radius_um}' \\
        --sorter.split_radius_um '${params.spikesorting.lupin.sorter.split_radius_um}' \\
        --sorter.template_radius_um '${params.spikesorting.lupin.sorter.template_radius_um}' \\
        --sorter.freq_min '${params.spikesorting.lupin.sorter.freq_min}' \\
        --sorter.freq_max '${params.spikesorting.lupin.sorter.freq_max}' \\
        --sorter.cache_preprocessing_mode '${params.spikesorting.lupin.sorter.cache_preprocessing_mode}' \\
        --sorter.peak_sign '${params.spikesorting.lupin.sorter.peak_sign}' \\
        --sorter.detect_threshold '${params.spikesorting.lupin.sorter.detect_threshold}' \\
        --sorter.n_peaks_per_channel '${params.spikesorting.lupin.sorter.n_peaks_per_channel}' \\
        --sorter.n_svd_components_per_channel '${params.spikesorting.lupin.sorter.n_svd_components_per_channel}' \\
        --sorter.n_pca_features '${params.spikesorting.lupin.sorter.n_pca_features}' \\
        --sorter.clustering_recursive_depth '${params.spikesorting.lupin.sorter.clustering_recursive_depth}' \\
        --sorter.ms_before '${params.spikesorting.lupin.sorter.ms_before}' \\
        --sorter.ms_after '${params.spikesorting.lupin.sorter.ms_after}' \\
        --sorter.template_sparsify_threshold '${params.spikesorting.lupin.sorter.template_sparsify_threshold}' \\
        --sorter.template_min_snr_ptp '${params.spikesorting.lupin.sorter.template_min_snr_ptp}' \\
        --sorter.template_max_jitter_ms '${params.spikesorting.lupin.sorter.template_max_jitter_ms}' \\
        --sorter.template_matching_engine '${params.spikesorting.lupin.sorter.template_matching_engine}' \\
        --sorter.min_firing_rate '${params.spikesorting.lupin.sorter.min_firing_rate}' \\
        --sorter.gather_mode '${params.spikesorting.lupin.sorter.gather_mode}' \\
        --sorter.seed '${params.spikesorting.lupin.sorter.seed}' \\
        --sorter.save_array '${params.spikesorting.lupin.sorter.save_array}' \\
        --sorter.debug '${params.spikesorting.lupin.sorter.debug}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
