xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : This module provides document functions
 : and serves as a proxy to document type specific functions.
 : Labels are delegated to the work, source and TEI text modules, depending on the document type.
 :
 : @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
 :)

 module namespace doc = "http://www.edirom.de/xquery/document";

(: IMPORTS ================================================================= :)


import module namespace source="http://www.edirom.de/xquery/source" at "source.xqm";
import module namespace teitext="http://www.edirom.de/xquery/teitext" at "teitext.xqm";
import module namespace work="http://www.edirom.de/xquery/work" at "work.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace edirom="http://www.edirom.de/ns/1.3";
declare namespace mei="http://www.music-encoding.org/ns/mei";
declare namespace tei="http://www.tei-c.org/ns/1.0";

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns a comma separated list of document labels
 :
 : @param $docs The URIs of the documents to process
 : @param $edition The edition used to determine the label language
 : @return The labels, separated by ", "
 : @see doc:getDocumentLabel
 :)
declare function doc:getDocumentsLabels($docs as xs:string*, $edition as xs:string) as xs:string {

    string-join(
        doc:getDocumentsLabelsAsArray($docs, $edition)
    , ', ')

};

(:~
 : Returns a sequence of document labels
 :
 : @param $docs The URIs of the documents to process
 : @param $edition The edition used to determine the label language
 : @return One label per document, in the order of the input
 : @see doc:getDocumentLabel
 :)
declare function doc:getDocumentsLabelsAsArray($docs as xs:string*, $edition as xs:string) as xs:string* {

    for $doc in $docs
    return
        doc:getDocumentLabel($doc, $edition)

};

(:~
 : Returns a document's label.
 : The document is checked for being a work, a source or a TEI text, in this order,
 : and the label function of the first matching module is used.
 :
 : @param $doc The URI of the document to process
 : @param $edition The edition used to determine the label language
 : @return The label, or an empty string if the document is of none of the supported types
 :)
declare function doc:getDocumentLabel($doc as xs:string, $edition as xs:string) as xs:string {

    if(work:isWork($doc)) then
        (work:getLabel($doc, $edition))
    
    else if(source:isSource($doc)) then
        (source:getLabel($doc, $edition))
    
    else if(teitext:isText($doc)) then
        (teitext:getLabel($doc, $edition))

    else
        ('')

};