xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns preferences as JSON or XML.
 :
 : In JSON mode the default preferences and the preferences of the given edition are
 : merged into one map. Each entry becomes a key/value pair, and all web-component
 : definitions are grouped under the key "web-components" together with their options.
 : In any other mode the default preferences document is returned as XML.
 :
 : @param $mode output mode; "json" for JSON, anything else for XML (request parameter)
 : @param $edition ID of the edition whose preferences are merged in (request parameter)
 : @return JSON streamed to the response in "json" mode, otherwise the default preferences XML
 :
 : @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
 :)

(: IMPORTS ================================================================= :)

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace response = "http://exist-db.org/xquery/response";
declare namespace pref = "http://www.edirom.de/ns/prefs/1.0";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "application/xml";
declare option output:method "xml";
declare option output:indent "yes";

(: QUERY BODY ============================================================== :)

let $mode := request:get-parameter('mode', '')
let $edition := request:get-parameter('edition', '')

let $file := eutil:getDoc($eutil:default-prefs-location)

let $projectFile := eutil:getDoc(edition:getPreferencesURI($edition))

return
    if ($mode = 'json') then (
        let $serializationParameters := "method=text media-type=application/json encoding=utf-8"
        let $outputOptions :=
            <output:serialization-parameters>
                <output:method>json</output:method>
            </output:serialization-parameters>
        let $data := 
            map:merge((
                $file//(pref:entry|entry) ! map:entry(./string(@key), ./string(@value)), 
                $projectFile//(pref:entry|entry) ! map:entry(./string(@key), ./string(@value)),
                map:entry(
                    "web-components",
                    map:merge(
                        ($file//*[local-name() = 'web-component'], $projectFile//*[local-name() = 'web-component']) ! map:entry(./string(@key),
                            map:merge(
                                .//(pref:option|option) ! map:entry(./string(@key), ./string(@value))
                            )
                        )
                    )
                ) 
            ))
        return
            response:stream($data => serialize($outputOptions), $serializationParameters)
    ) else
        ($file)