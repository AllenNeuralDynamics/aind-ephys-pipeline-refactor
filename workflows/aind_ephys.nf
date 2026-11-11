//
// AIND ephys pipeline: job dispatch -> preprocessing -> spike sorting -> postprocessing ->
// curation -> visualization -> results collection -> QC, plus NWB export and provenance
//
include { EPHYS_JOBDISPATCH      } from '../modules/local/ephys/jobdispatch'
include { EPHYS_PREPROCESSING    } from '../modules/local/ephys/preprocessing'
include { EPHYS_POSTPROCESSING   } from '../modules/local/ephys/postprocessing'
include { EPHYS_CURATION         } from '../modules/local/ephys/curation'
include { EPHYS_VISUALIZATION    } from '../modules/local/ephys/visualization'
include { EPHYS_RESULTSCOLLECTOR } from '../modules/local/ephys/resultscollector'
include { EPHYS_QUALITYCONTROL   } from '../modules/local/ephys/qualitycontrol'
include { EPHYS_QCCOLLECTOR      } from '../modules/local/ephys/qccollector'
include { EPHYS_PROVENANCE       } from '../modules/local/ephys/provenance'
include { NWB_ECEPHYS            } from '../modules/local/nwb/ecephys'
include { NWB_UNITS              } from '../modules/local/nwb/units'
include { SPIKESORT              } from '../subworkflows/local/spikesort'

workflow AIND_EPHYS {

    take:
    samplesheet     // list: [ meta [id], zarr, start, end ], one per sample sheet row

    main:
    // results: outputDir (RESULTS_PATH, or -output-dir); unset RESULTS_PATH makes it a folder named "null"
    if( !System.getenv('RESULTS_PATH') && workflow.outputDir.name == 'null' ) {
        error "No results directory: set the RESULTS_PATH environment variable or pass -output-dir <dir>"
    }
    // the rows' streams, read in place: all from one session, each stream once; empty start/end = whole recording
    def rows = samplesheet.collect { meta, zarr, start, end ->
        [ meta, zarr.toString().replaceAll('/+$', ''), start ?: null, end ?: null ]
    }
    def sessions = rows.collect { row -> row[1].replaceFirst(~'/(ecephys/)?ecephys_compressed/[^/]+$', '') }.unique()
    if( sessions.size() != 1 ) {
        error "All sample sheet rows must come from one session, found: ${sessions.join(', ')}"
    }
    def session = sessions[0]
    def streams = rows.collect { row -> row[1].tokenize('/').last() }
    def repeated = streams.findAll { stream -> streams.count(stream) > 1 }.unique()
    if( repeated ) {
        error "Each stream can appear only once in the sample sheet: ${repeated.join(', ')}"
    }
    def reversed = rows.findAll { _meta, _zarr, start, end -> start != null && end != null && start >= end }
    if( reversed ) {
        error "start must be before end: ${reversed.collect { row -> row[0].id }.join(', ')}"
    }
    println "SESSION: ${session} (${rows.size()} streams)"
    println "OUTPUT DIR: ${workflow.outputDir}"
    println "SORTER: ${params.sorter}"

    // Provenance: pipeline version, command line and the parameters of the run
    def provenance = [
        pipeline_url: workflow.manifest.homePage,
        pipeline_version: workflow.manifest.version,
        sorter: params.sorter,
        command_line: workflow.commandLine,
        parameters: params
    ]
    EPHYS_PROVENANCE ( groovy.json.JsonOutput.toJson(provenance) )

    // Only the session's metadata files are staged (data_description.json, subject.json, ...); the Zarr streams
    // stay on S3 and each step reads the chunks it needs
    def ch_session = channel.fromPath("${session}/*.json", checkIfExists: true).collect()

    // Job dispatch: one task per sample sheet row; its job_<id>[_<n>].json files (per segment / shank) carry
    // meta [id: job_<id>[_<n>]]
    EPHYS_JOBDISPATCH ( channel.fromList(rows), ch_session )

    def ch_max_duration = EPHYS_JOBDISPATCH.out.max_duration_file.map { duration_file -> duration_file.text.trim() }
    ch_max_duration.view { minutes -> "Max recording duration: ${minutes}min" }

    def ch_jobs = EPHYS_JOBDISPATCH.out.jobs.flatten().map { job -> [ [ id: job.baseName ], job ] }
    // every row's jobs, for the steps that run once per session (results collector, NWB)
    def ch_all_jobs = EPHYS_JOBDISPATCH.out.jobs.flatten().collect()

    // Preprocessing (one task per job)
    EPHYS_PREPROCESSING ( ch_jobs, ch_session )

    // Spike sorting with the selected sorter (one task per job)
    SPIKESORT (
        params.sorter,
        EPHYS_PREPROCESSING.out.preprocessed
            .join( EPHYS_PREPROCESSING.out.binary, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.motion, failOnMismatch: true, failOnDuplicate: true )
    )

    // Postprocessing (one task per job)
    EPHYS_POSTPROCESSING (
        ch_jobs
            .join( EPHYS_PREPROCESSING.out.preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.binary, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.motion, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.spikesorted, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Curation (one task per job)
    EPHYS_CURATION ( EPHYS_POSTPROCESSING.out.postprocessed )

    // Visualization (one task per job)
    EPHYS_VISUALIZATION (
        ch_jobs
            .join( EPHYS_PREPROCESSING.out.preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.viz, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_POSTPROCESSING.out.postprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.unit_labels, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.data_process, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Results collection: the files of every job (an empty list when a step produced none)
    def ch_data_process = EPHYS_PREPROCESSING.out.data_process
        .mix( SPIKESORT.out.data_process, EPHYS_POSTPROCESSING.out.data_process,
              EPHYS_CURATION.out.data_process, EPHYS_VISUALIZATION.out.data_process )
    EPHYS_RESULTSCOLLECTOR (
        ch_session,
        ch_all_jobs,
        EPHYS_PREPROCESSING.out.preprocessed.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_PREPROCESSING.out.binary.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_PREPROCESSING.out.motion.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        SPIKESORT.out.spikesorted.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        SPIKESORT.out.motion.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_POSTPROCESSING.out.postprocessed.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_CURATION.out.curation.mix( EPHYS_CURATION.out.unit_labels )
            .map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_VISUALIZATION.out.visualization.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        ch_data_process.map { _meta, files -> files }.flatten().collect().ifEmpty([])
    )
    def ch_collected = EPHYS_RESULTSCOLLECTOR.out.collected.collect()

    // Quality control (one task per job): starts as soon as this job's steps are done, from its own outputs
    EPHYS_QUALITYCONTROL (
        ch_jobs
            .join( EPHYS_PREPROCESSING.out.preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_POSTPROCESSING.out.postprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.curation, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.unit_labels, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_VISUALIZATION.out.visualization, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_PREPROCESSING.out.data_process, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Quality control collection
    EPHYS_QCCOLLECTOR (
        EPHYS_QUALITYCONTROL.out.json.collect(),
        EPHYS_QUALITYCONTROL.out.figures.collect()
    )

    // NWB: raw/LFP data, then the sorted units added to it
    NWB_ECEPHYS ( ch_session, ch_all_jobs )
    NWB_UNITS (
        ch_session,
        ch_all_jobs,
        ch_collected,
        NWB_ECEPHYS.out.nwb.flatten().collect()
    )

    emit:
    // published by main.nf into outputDir
    results = EPHYS_PROVENANCE.out.provenance
        .mix( EPHYS_RESULTSCOLLECTOR.out.collected, EPHYS_RESULTSCOLLECTOR.out.metadata,
              EPHYS_QCCOLLECTOR.out.json, EPHYS_QCCOLLECTOR.out.figures )
    nwb     = NWB_UNITS.out.nwb.mix( NWB_UNITS.out.error )
}
