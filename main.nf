#!/usr/bin/env nextflow
/*
 * AIND Ephys Pipeline
 * https://github.com/AllenNeuralDynamics/aind-ephys-pipeline-refactor
 *
 * Usage:
 *   nextflow run main.nf -profile docker --input samplesheet.csv [--sorter kilosort4]
 *   nextflow run main.nf -profile apptainer --input samplesheet.csv
 *
 * Every parameter and its default is in nextflow.config (described in nextflow_schema.json).
 * Results go to outputDir (RESULTS_PATH, or -output-dir <dir>).
 */

include { validateParameters; samplesheetToList } from 'plugin/nf-schema'
include { AIND_EPHYS                            } from './workflows/aind_ephys'

workflow {
    main:
    // every parameter against nextflow_schema.json (types, allowed values, unknown parameters)
    validateParameters()
    // the sample sheet: one row per Zarr stream, [ meta [id], zarr, start, end ]
    AIND_EPHYS ( samplesheetToList(params.input, "${projectDir}/assets/schema_input.json") )

    publish:
    results = AIND_EPHYS.out.results
    nwb     = AIND_EPHYS.out.nwb
}

// Published outputs, relative to outputDir
output {
    results {       // collected results, quality control, provenance.json
        path '.'
    }
    nwb {           // NWB files
        path 'nwb'
    }
}
