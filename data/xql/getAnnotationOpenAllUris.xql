xquery version "3.1";

(:
 : Copyright: For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the URIs of all participants of an annotation, one line per referenced document.
 :
 : The participants are taken from the annotation's @plist. For each document, the URIs are
 : separated by spaces, so that every line can be opened as one window. Consecutive measures of a
 : source are merged into a single URI with a <code>tstamp2</code> parameter. Documents that are
 : neither a source nor a text are ignored.
 :
 : Request parameters:
 : <ul>
 :   <li><code>uri</code>: URI of the document containing the annotation</li>
 :   <li><code>annotId</code>: xml:id of the annotation</li>
 : </ul>
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";
import module namespace teitext = "http://www.edirom.de/xquery/teitext" at "../xqm/teitext.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "text";
declare option output:media-type "text/plain";

(:~
 : Collects the participants of an annotation and groups them by document.
 :
 : Duplicate entries in @plist are removed first. Sources are handled by
 : local:getSourceParticipants(), texts are returned as the space-separated list of their
 : participants, and all other documents are skipped.
 :
 : @param $annot The mei:annot element
 : @return One string per referenced source or text, containing space-separated URIs
 :)
declare function local:getParticipants($annot as element()) as xs:string* {
    
    (: an @plist may name the same participant more than once. A repeated measure is not a second
       measure, and left in it breaks the range detection in local:getStartIdsOfRange(): the
       repetition is not the document-order successor of its own first occurrence, so every
       repeated measure would start a new range and thereby a window of its own. :)
    let $participants := distinct-values(tokenize(normalize-space($annot/@plist), ' '))
    let $docs := distinct-values(for $p in $participants
    return
        substring-before($p, '#'))
    return
        for $doc in $docs
        return
            
            if (source:isSource($doc))
            then
                (local:getSourceParticipants($participants[starts-with(., $doc)], $doc))
            
            else
                if (teitext:isText($doc))
                then
                    (string-join($participants[starts-with(., $doc)], ' '))
                
                else
                    ()
};

(:~
 : Builds the URIs of all participants within one source.
 :
 : The participants are resolved and sorted in document order. Elements other than measures are
 : returned as <code>doc#id</code>; measures are merged into ranges by local:groupSourceParticipants().
 :
 : @param $participants The @plist entries belonging to the source
 : @param $doc The URI of the source
 : @return A single string with the distinct, space-separated URIs
 :)
declare function local:getSourceParticipants($participants as xs:string*, $doc as xs:string) as xs:string* {
    let $elems := for $p in $participants
    let $id := substring-after($p, '#')
    let $elem := eutil:getDoc($doc)/id($id)
        order by count($elem/preceding::*)
    return
        $elem
    
    (: distinct-values(): a virtual measure ID names a measure designation within an mdiv, not a
       single measure element, so the participants of one designation in n parts collapse onto one
       and the same URI. Emitting it n times would open n identical windows. :)
    return
        string-join(
        distinct-values(
        (for $elem in $elems[local-name() != 'measure']
        return
            concat($doc, '#', $elem/@xml:id)
        ,
        if (count($elems[local-name() = 'measure']) gt 0) then
            (local:groupSourceParticipants($elems[local-name() = 'measure'], $doc))
        else
            ()
        ))
        , ' ')
};

(:~
 : Merges consecutive measures into ranges and creates one URI per range.
 :
 : A range of more than one measure gets the parameter <code>?tstamp2=Nm+0</code>, where N is the
 : number of additional measures. For measures inside an mei:part the virtual measure ID is used
 : instead of the xml:id.
 :
 : @param $elems The measures in document order
 : @param $doc The URI of the source
 : @return One URI per measure range
 :)
declare function local:groupSourceParticipants($elems as node()*, $doc as xs:string) as xs:string* {
    let $startIds := ($elems[1]/string(@xml:id), local:getStartIdsOfRange($elems, 2, $elems[1]/string(@xml:id)))
    return
        for $startId in distinct-values($startIds)
        let $elem := $elems/id($startId)
        let $measureCount := count(index-of($startIds, $startId)) - 1
        let $tstamp2 := if ($measureCount gt 0)
        then
            (concat('?tstamp2=', $measureCount, 'm+0'))
        else
            ('')
        let $isInPart := exists(eutil:getDoc($doc)/id($startId)/ancestor::mei:part)
        return
            if ($isInPart)
            then
                concat($doc, '#', source:get-virtual-measure-id($elem), $tstamp2)
            else
                concat($doc, '#', $startId, $tstamp2)
};

(:~
 : Gets the measure sequence a measure belongs to, i.e. its mei:part in partwise sources and its
 : mei:mdiv otherwise. One range may only run inside one such sequence, since the last measure of
 : a part and the first of the next are document-order neighbours without being musical ones.
 :
 : @param $measure The measure to check
 : @return The enclosing mei:part or mei:mdiv, or the empty sequence if there is none
 :)
declare function local:getMeasureScope($measure as node()) as element()? {
    ($measure/ancestor::mei:part[1], $measure/ancestor::mei:mdiv[1])[1]
};

(:~
 : Determines for each measure from a given position onwards the xml:id of the first measure of
 : its range. A measure continues the current range if it is in the same scope as its predecessor
 : and directly follows it; otherwise it starts a new range.
 :
 : @param $elems The measures in document order
 : @param $pos The 1-based position of the measure to examine
 : @param $id The xml:id of the first measure of the current range
 : @return One range start ID per measure from $pos onwards
 :)
declare function local:getStartIdsOfRange($elems as node()*, $pos as xs:integer, $id as xs:string) as xs:string* {
    if ($elems[$pos])
    then
        (
        if (local:getMeasureScope($elems[$pos - 1]) is local:getMeasureScope($elems[$pos])
            and count($elems[$pos - 1]/preceding::mei:measure) = count($elems[$pos]/preceding::mei:measure) - 1)
        then
            (($id, local:getStartIdsOfRange($elems, $pos + 1, $id)))
        else
            (($elems[$pos]/string(@xml:id), local:getStartIdsOfRange($elems, $pos + 1, $elems[$pos]/string(@xml:id))))
        )
    else
        ()
};

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $annotId := request:get-parameter('annotId', '')
let $doc := eutil:getDoc($uri)
let $annot := $doc/id($annotId)

return
    string-join(local:getParticipants($annot), '
    ')