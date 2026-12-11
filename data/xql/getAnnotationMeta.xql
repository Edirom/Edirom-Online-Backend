xquery version "3.1";

(:
 : Copyright: For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
    Returns the HTML for a specific annotation for an AnnotationView.

    The HTML contains a meta box with the annotation's priority, categories, taxonomy properties,
    source sigla and annotation ID. Labels are localised via the edition's language files.
    In <code>taxonomies</code> mode the flattened priority and category fields are labelled as
    "legacy" and are omitted completely if the annotation is fully expressed by taxonomies.

    Request parameters:
    <ul>
        <li><code>uri</code>: URI of the annotation in the form <code>document#xml:id</code></li>
        <li><code>edition</code>: xmldb-URI of the Edirom edition file</li>
        <li><code>lang</code>: language code for the labels</li>
        <li><code>mode</code>: optional; <code>taxonomies</code> adds taxonomy information</li>
    </ul>

    @author <a href="mailto:kepper@edirom.de">Johannes Kepper</a>
    @author <a href="mailto:bohl@edirom.de">Benjamin W. Bohl</a>
:)

(: TODO move a way from returning HTML for Edirom-API 2.0 :)

(: IMPORTS ================================================================= :)

import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";
import module namespace doc = "http://www.edirom.de/xquery/document" at "../xqm/document.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";
import module namespace taxonomy = "http://www.edirom.de/xquery/taxonomy" at "../xqm/taxonomy.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "xhtml";
declare option output:media-type "text/html";

(: QUERY BODY ============================================================== :)

(: request parameters and the annotation to describe :)
let $lang := request:get-parameter('lang', '')
let $edition := request:get-parameter('edition', '')
let $uri := request:get-parameter('uri', '')
let $mode := request:get-parameter('mode', '')
let $docUri := substring-before($uri, '#')
let $internalId := substring-after($uri, '#')
let $doc := eutil:getDoc($docUri)
let $annot := $doc/id($internalId)

let $participants := annotation:getParticipants($annot)

(: TODO deprecate below categories and priorities fields with Edirom-Online-API 2.0.0 :)
(: omit the flattened fields only when this annotation's classification is fully expressible
   as taxonomy fields, mirroring annotation:annotationsToJSON :)
let $hideLegacyFields := $mode eq 'taxonomies' and annotation:is-fully-taxonomised($annot)
let $legacyStringSuffix := if($mode eq 'taxonomies') then ' (legacy)' else ''
let $priority := annotation:getPriorityLabel($annot)
let $priorityLabel := switch ($priority)
     case ""
         return
             ()
     default return
         eutil:getLanguageString('view.window.AnnotationView_Priority', ()) || $legacyStringSuffix

 let $categories := annotation:get-category-labels-as-sequence($annot)
 let $categoriesLabel :=
    switch (count($categories))
        case 0 return ()
        case 1 return
             eutil:getLanguageString('view.window.AnnotationView_Category', ()) || $legacyStringSuffix
        default return
         eutil:getLanguageString('view.window.AnnotationView_Categories', ()) || $legacyStringSuffix

(: TODO deprecate above categories and priorities fields with Edirom-Online-API 2.0.0 :)

(: taxonomy properties, only filled in taxonomies mode :)
let $taxonomiesArray := if($mode eq 'taxonomies') 
    then 
        (: return taxonomy array :)
        annotation:get-referenced-categories-as-taxonomy-array($annot, $doc, $lang) 
    else 
        (: return empty array :)
        array {}

(: source sigla and their singular/plural label :)
let $sigla := source:getSiglaAsArray($participants)
let $siglaLabel := switch (count($sigla))
    case 0 return
        ()
    case 1 return
        eutil:getLanguageString('view.window.AnnotationView_Source', ())
    default return
        eutil:getLanguageString('view.window.AnnotationView_Sources', ())

let $annotIDlabel := eutil:getLanguageString('view.window.AnnotationView_AnnotationID', ())

return

    <div class="annotView">
        <div class="metaBox">
            {
                if($hideLegacyFields) then
                    ()
                else (
                    (: TODO deprecate priority field with Edirom-Online-API 2.0.0 :)
                    <div class="property priority">
                        <div class="key">{$priorityLabel}</div>
                        <div class="value">{$priority}</div>
                    </div>,
                    (: TODO deprecate categories field with Edirom-Online-API 2.0.0 :)
                    <div class="property categories">
                        <div class="key">{$categoriesLabel}</div>
                        <div class="value">{string-join($categories, ', ')}</div>
                    </div>
                )
            }
            {
                for $t in $taxonomiesArray?*
                (: TODO process single vs. _multiple for keys :)
                return
                    <div class="property taxonomy-{$t('id')}">
                        <div class="key">{
                            (: mirror the frontend: a real @label is used as-is, otherwise the
                               identifier is looked up in the locale files (id as last resort) :)
                            if ($t('label') != $t('id')) then
                                $t('label')
                            else switch(array:size($t('items')))
                                case 1 return
                                    (eutil:getLanguageString(edition:getLanguageFileURI($edition, $lang), $t('id'), (), $lang), $t('id'))[1]
                                default return
                                    (: for more than one item try to fetch plural label, fallback to singular, then to id :)
                                    (eutil:getLanguageString(edition:getLanguageFileURI($edition, $lang), $t('id') || '_multiple', (), $lang),
                                     eutil:getLanguageString(edition:getLanguageFileURI($edition, $lang), $t('id'))
                                     )[1]
                        }</div>
                        <div class="value">{string-join($t('items')?*?name, ', ')}</div>
                    </div>
            }<!--<div class="property sourceLabel">
                <div class="key">{$sourcesLabel}</div>
                <div class="value">{string-join($sources, ', ')}</div>
            </div>-->
            <div class="property sourceSiglums">
                <div class="key">{$siglaLabel}</div>
                <div class="value">{string-join($sigla, ', ')}</div>
            </div>
            <div class="property annotID">
                <div class="key">{$annotIDlabel}</div>
                <div class="value">{$internalId}</div>
            </div>
        </div>
    </div>