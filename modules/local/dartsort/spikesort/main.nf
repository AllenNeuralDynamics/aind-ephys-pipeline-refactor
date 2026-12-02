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
        --sorter.do_motion_estimation '${params.dartsort_do_motion_estimation}' \\
        --sorter.already_preprocessed '${params.dartsort_already_preprocessed}' \\
        --sorter.preprocessing '${params.dartsort_preprocessing}' \\
        --sorter.preprocessing_dtype '${params.dartsort_preprocessing_dtype}' \\
        --sorter.subsampling_spikes_per_channel '${params.dartsort_subsampling_spikes_per_channel}' \\
        --sorter.matching_iterations '${params.dartsort_matching_iterations}' \\
        --sorter.dredge_only '${params.dartsort_dredge_only}' \\
        --sorter.n_jobs_cpu '${params.dartsort_n_jobs_cpu}' \\
        --sorter.n_jobs_gpu '${params.dartsort_n_jobs_gpu}' \\
        --sorter.motion_n_jobs_gpu '${params.dartsort_motion_n_jobs_gpu}' \\
        --sorter.n_jobs_small_gpu '${params.dartsort_n_jobs_small_gpu}' \\
        --sorter.device '${params.dartsort_device}' \\
        --sorter.executor '${params.dartsort_executor}' \\
        --sorter.chunk_length_samples '${params.dartsort_chunk_length_samples}' \\
        --sorter.work_in_tmpdir '${params.dartsort_work_in_tmpdir}' \\
        --sorter.copy_recording_to_tmpdir '${params.dartsort_copy_recording_to_tmpdir}' \\
        --sorter.workdir_copier '${params.dartsort_workdir_copier}' \\
        --sorter.workdir_follow_symlinks '${params.dartsort_workdir_follow_symlinks}' \\
        --sorter.tmpdir_parent '${params.dartsort_tmpdir_parent}' \\
        --sorter.save_intermediates '${params.dartsort_save_intermediates}' \\
        --sorter.save_final_features '${params.dartsort_save_final_features}' \\
        --sorter.ms_before '${params.dartsort_ms_before}' \\
        --sorter.ms_after '${params.dartsort_ms_after}' \\
        --sorter.alignment_ms '${params.dartsort_alignment_ms}' \\
        --sorter.deduplication_ms '${params.dartsort_deduplication_ms}' \\
        --sorter.peak_sign '${params.dartsort_peak_sign}' \\
        --sorter.voltage_threshold '${params.dartsort_voltage_threshold}' \\
        --sorter.motion_voltage_threshold '${params.dartsort_motion_voltage_threshold}' \\
        --sorter.temporal_pca_rank '${params.dartsort_temporal_pca_rank}' \\
        --sorter.feature_ms_before '${params.dartsort_feature_ms_before}' \\
        --sorter.feature_ms_after '${params.dartsort_feature_ms_after}' \\
        --sorter.subtraction_radius_um '${params.dartsort_subtraction_radius_um}' \\
        --sorter.deduplication_radius_um '${params.dartsort_deduplication_radius_um}' \\
        --sorter.featurization_radius_um '${params.dartsort_featurization_radius_um}' \\
        --sorter.fit_radius_um '${params.dartsort_fit_radius_um}' \\
        --sorter.localization_radius_um '${params.dartsort_localization_radius_um}' \\
        --sorter.nn_denoiser_class_name '${params.dartsort_nn_denoiser_class_name}' \\
        --sorter.nn_denoiser_pretrained_path '${params.dartsort_nn_denoiser_pretrained_path}' \\
        --sorter.amplitude_scaling_stddev '${params.dartsort_amplitude_scaling_stddev}' \\
        --sorter.amplitude_scaling_boundary '${params.dartsort_amplitude_scaling_boundary}' \\
        --sorter.temporal_upsamples '${params.dartsort_temporal_upsamples}' \\
        --sorter.rigid '${params.dartsort_rigid}' \\
        --sorter.probe_boundary_padding_um '${params.dartsort_probe_boundary_padding_um}' \\
        --sorter.spatial_bin_length_um '${params.dartsort_spatial_bin_length_um}' \\
        --sorter.temporal_bin_length_s '${params.dartsort_temporal_bin_length_s}' \\
        --sorter.smoothing_um '${params.dartsort_smoothing_um}' \\
        --sorter.smoothing_s '${params.dartsort_smoothing_s}' \\
        --sorter.window_step_um '${params.dartsort_window_step_um}' \\
        --sorter.window_scale_um '${params.dartsort_window_scale_um}' \\
        --sorter.window_margin_um '${params.dartsort_window_margin_um}' \\
        --sorter.max_dt_s '${params.dartsort_max_dt_s}' \\
        --sorter.max_disp_um '${params.dartsort_max_disp_um}' \\
        --sorter.correlation_threshold '${params.dartsort_correlation_threshold}' \\
        --sorter.min_amplitude '${params.dartsort_min_amplitude}' \\
        --sorter.speed_limit_um_per_s '${params.dartsort_speed_limit_um_per_s}' \\
        --sorter.max_dist_from_median_um '${params.dartsort_max_dist_from_median_um}' \\
        --sorter.median_neighborhood_bins '${params.dartsort_median_neighborhood_bins}' \\
        --sorter.motion_batching_mode '${params.dartsort_motion_batching_mode}' \\
        --sorter.motion_chunk_len_s '${params.dartsort_motion_chunk_len_s}' \\
        --sorter.fit_matching_models_only '${params.dartsort_fit_matching_models_only}' \\
        --sorter.save_full_final_residual '${params.dartsort_save_full_final_residual}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
